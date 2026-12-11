# Build all SNS CSS tools on Linux
#
# Can also build on Mac, but will try to run the Linux binaries
# with `-help` to show that they're basically fine
#
# Needs parallel folders checked out from git:
#  phoebus                    Common code
#  phoebus-sns                SNS additions
#
# Start `build.sh` in phoebus-sns
#
# Relies on:
# /opt/apache-maven           Apache maven
# /opt/apache-ant             Apache ant
# /opt/jdk-25                 JDK used to build everything for all architectures
# /opt/jdks/windows/jdk       JDK bundled with windows executable
# /opt/jdks/mac/jdk           JDK bundled with old mac executable
# /opt/jdks/mac-aarch64/jdk   JDK bundled with new mac executable
# /opt/jdks/linux/jdk         JDK bundled with linux x86 executable
#
# When building on linux, /opt/jdk-25 and /opt/jdks/linux/jdk may be the same,
# but they're kept different because we typically build with a recent
# long term service LTS snapshot of the JDK,
# creating class files that need AT LEAST that JDK,
# yet already bundle and run a newer JDK.


if [ -d product-sns ]
then
    echo "Invoked in phoebus-sns"
    cd ../phoebus
else
    echo "Must invoke in phoebus-sns"
    exit
fi

PARENT_VERSION=`xpath -q -e '/project/version/text()'  ../phoebus/pom.xml`
SNS_VERSION=`xpath -q -e '/project/properties/phoebus.version/text()' ../phoebus-sns/pom.xml`
if [ "$PARENT_VERSION" == "$SNS_VERSION" ]
then
    echo "Both phoebus and the SNS additions use version $PARENT_VERSION"
else
    echo "Phoebus version $PARENT_VERSION differs from SNS additions which use $SNS_VERSION"
    exit -1
fi

if [ -z "$WORKSPACE" ]
then
    # Get JAVA_HOME from environment, get version from git
    echo "Plain Linux setup"
    B=`git rev-parse --abbrev-ref HEAD`
else
    # Use locations on Jenkins host
    echo "Running under Jenkins"
    B=`echo $GIT_BRANCH | sed 's/.*\///'`
    M2_HOME=/opt/apache-maven
    ANT_HOME=/opt/apache-ant
    JAVA_HOME=/opt/jdk-25
fi

echo "M2_HOME=$M2_HOME"
echo "ANT_HOME=$ANT_HOME"
echo "JAVA_HOME=$JAVA_HOME"
echo "ORACLE_JDBC_JAR=$ORACLE_JDBC_JAR"

export PATH="$M2_HOME/bin:$ANT_HOME/bin:$JAVA_HOME/bin:$PATH"

D=`date +'%Y-%m-%d %H:%M'`
VERSION="$B $D"

echo "============================================="
echo "VERSION: $VERSION"
echo "============================================="

java -version
ant  -version
mvn  -version

rm -f *.zip

# Create Javadoc
( cd app/display/editor;  ant -f javadoc.xml clean all )

# Create documentation
# Relies in pixi, https://pixi.sh/latest/
( cd docs; pixi run clean )
( cd docs; pixi run build )
# The following 'ant clean' steps will remove the javadoc,
# but we now have it copied into the documentation, so no problem.

# Create Update info
URL='https://controlssoftware.sns.ornl.gov/css_phoebus/nightly/phoebus-$(arch).zip'
sh app/update/mk_update_settings.sh $URL > phoebus-product/settings.ini


echo "## Setting 'version'"
git checkout -- core/ui/src/main/resources/org/phoebus/ui/application/messages.properties
file=core/ui/src/main/resources/org/phoebus/ui/application/messages.properties
escaped_version=$(printf '%s\n' "$VERSION" | sed 's/[\\&|]/\\&/g')
sed -i.bak "s|\${version}|$escaped_version|" "$file" && rm "$file.bak"
git diff core/ui/src/main/resources/org/phoebus/ui/application/messages.properties

# Example for removing a build target
#sed -i 's/<ant target="service-alarm-logger" dir="services\/alarm-logger"\/>//'  build.xml
#sed -i 's/<ant target="dist" dir="services\/alarm-logger"\/>//'                  build.xml

cd ../phoebus-sns

# Cleanup
rm -f *.zip

echo "## Setting Update URL"
URL='https://controlssoftware.sns.ornl.gov/css_phoebus/nightly/product-sns-$(arch).zip'
git checkout -- product-sns/settings.ini
sh ../phoebus/app/update/mk_update_settings.sh $URL >> product-sns/settings.ini
git diff product-sns/settings.ini

# Build for all platforms
# Main difference is the `javafx.platform` setting to pick the OS-specific JFX lib.
# Use maven to get target platform, then tend to build with ant.
# For test also build with maven for one of the platforms.

echo "============================================="
echo " Windows ------------------------------------"
echo "============================================="

# Get deps for windows
( cd ../phoebus/dependencies; mvn -Djavafx.platform=win clean install )
rm -f ../phoebus/dependencies/phoebus-target/target/lib/*log4j*
# Zip phoebus-target
rm -f phoebus-target-win.zip
zip -qr phoebus-target-win.zip ../phoebus/dependencies/phoebus-target/target/lib/

# Build Windows products
ant clean dist
mv ../phoebus/phoebus-product/target/phoebus-*-win.zip .
mv product-sns/target/product-sns-*-win.zip .

# Remove the linux starter, since windows user tend to not see file extensions
# and phoebus.sh looks just like phoebus.bat
PROD=`echo product-sns-*-win.zip | sed 's/-win.zip//'`
zip -d $PROD-win.zip $PROD/phoebus.sh
# Bundle JRE?
if [ -d /opt/jdks/windows ]
then
    WS=`pwd`
    ( cd /opt/jdks/windows; zip -q -r $WS/product-sns-*-win.zip jdk )
fi


echo "============================================="
echo " Mac  (Intel) -------------------------------"
echo "============================================="

( cd ../phoebus/dependencies; mvn -Djavafx.platform=mac clean install )
rm -f ../phoebus/dependencies/phoebus-target/target/lib/*log4j*
# Zip phoebus-target
rm -f phoebus-target-mac.zip
zip -qr phoebus-target-mac.zip ../phoebus/dependencies/phoebus-target/target/lib/

# Build Mac products
ant clean dist

# Bundle as Mac app (plain as well as SNS product)
( export JAVA_HOME=/opt/jdks/mac/jdk/Contents/Home;
  sh make_app.sh ../phoebus/phoebus-product/target/phoebus-*-mac.zip )
( export JAVA_HOME=/opt/jdks/mac/jdk/Contents/Home;
  sh make_app.sh product-sns/target/product-sns-*-mac.zip )


echo "============================================="
echo " Mac-aarch64 (Apple M2) ---------------------"
echo "============================================="

( cd ../phoebus/dependencies; mvn -Djavafx.platform=mac-aarch64 clean install )
rm -f ../phoebus/dependencies/phoebus-target/target/lib/*log4j*
# Zip phoebus-target
rm -f phoebus-target-mac-aarch64.zip
zip -qr phoebus-target-mac-aarch64.zip ../phoebus/dependencies/phoebus-target/target/lib/

# Build Mac products
ant clean dist

# Bundle as Mac app (plain as well as SNS product)
( export JAVA_HOME=/opt/jdks/mac-aarch64/jdk/Contents/Home;
  sh make_app.sh ../phoebus/phoebus-product/target/phoebus-*-mac-aarch64.zip )
( export JAVA_HOME=/opt/jdks/mac-aarch64/jdk/Contents/Home;
  sh make_app.sh product-sns/target/product-sns-*-mac-aarch64.zip )


echo "============================================="
echo " Linux  -------------------------------------"
echo "============================================="

# Build the SNS product with maven to test one complete maven build
mvn -DskipTests -Djavafx.platform=linux clean install
rm -f ../phoebus/dependencies/phoebus-target/target/lib/*log4j*

# Zip phoebus-target
rm -f phoebus-target-linux.zip
zip -qr phoebus-target-linux.zip ../phoebus/dependencies/phoebus-target/target/lib/

# Show command-line options, basic test that it 'runs'
java -jar product-sns/target/product-sns-*-SNAPSHOT.jar -help

# alarm logger only builds with maven, so use this one
( cd ../phoebus/services/alarm-logger/;
  ./alarm-logger.sh -help;
)
mv ../phoebus/services/alarm-logger/target/service-alarm-logger-*.zip alarm-logger.zip

# Build with ant (online help, dist)
ant clean dist
java -jar product-sns/target/product-sns-*.jar -help

# Create 'all widgets' file
(cd ../phoebus/app/display/model; ant all_widgets)
mv /tmp/all_widgets.bob .

mv ../phoebus/phoebus-product/target/phoebus-*-linux.zip .
mv product-sns/target/product-sns-*-linux.zip .
# Bundle JRE?
if [ -d /opt/jdks/linux ]
then
    WS=`pwd`
    ( cd /opt/jdks/linux; zip -q -r $WS/product-sns-*-linux.zip jdk )
fi

# Delete stuff we don't need
for Z in phoebus-[0-9].[0-9].[0-9]*.zip product-sns-[0-9].[0-9].[0-9]*.zip
do
   echo "Delete from $Z"
done
zip -d phoebus-[0-9].[0-9].[0-9]*-linux.zip           '*app-trends-rich-adapters*'
zip -d phoebus-[0-9].[0-9].[0-9]*-win.zip             '*app-trends-rich-adapters*'
zip -d phoebus-[0-9].[0-9].[0-9]*-mac.zip             '*app-trends-rich-adapters*'
zip -d phoebus-[0-9].[0-9].[0-9]*-mac-aarch64.zip     '*app-trends-rich-adapters*'
zip -d product-sns-[0-9].[0-9].[0-9]*-linux.zip       '*app-trends-rich-adapters*'
zip -d product-sns-[0-9].[0-9].[0-9]*-win.zip         '*app-trends-rich-adapters*'
zip -d product-sns-[0-9].[0-9].[0-9]*-mac.zip         '*app-trends-rich-adapters*'
zip -d product-sns-[0-9].[0-9].[0-9]*-mac-aarch64.zip '*app-trends-rich-adapters*'
zip -d product-sns-[0-9].[0-9].[0-9]*-linux.zip       '*app-alarm-logging-ui-*'
zip -d product-sns-[0-9].[0-9].[0-9]*-win.zip         '*app-alarm-logging-ui-*'
zip -d product-sns-[0-9].[0-9].[0-9]*-mac.zip         '*app-alarm-logging-ui-*'
zip -d product-sns-[0-9].[0-9].[0-9]*-mac-aarch64.zip '*app-alarm-logging-ui-*'


echo Show command line options
( cd ../phoebus/phoebus-product; ./phoebus.sh -help )
( cd ../phoebus/services/alarm-server; ./alarm-server.sh -help )
#( cd ../phoebus/services/alarm-logger; ./alarm-logger.sh -help )
( cd ../phoebus/services/scan-server; ./scan-server.sh -help )
( cd ../phoebus/services/archive-engine; sh archive-engine.sh -help )


# Rename
mv phoebus-[0-9].[0-9].[0-9]*-linux.zip                           phoebus-linux.zip
mv phoebus-[0-9].[0-9].[0-9]*-win.zip                             phoebus-win.zip
mv phoebus-[0-9].[0-9].[0-9]*-mac.zip                             phoebus-mac.zip
mv phoebus-[0-9].[0-9].[0-9]*-mac-aarch64.zip                     phoebus-mac-aarch64.zip
mv product-sns-[0-9].[0-9].[0-9]*-linux.zip                       product-sns-linux.zip
mv product-sns-[0-9].[0-9].[0-9]*-win.zip                         product-sns-win.zip
mv product-sns-[0-9].[0-9].[0-9]*-mac.zip                         product-sns-mac.zip
mv product-sns-[0-9].[0-9].[0-9]*-mac-aarch64.zip                 product-sns-mac-aarch64.zip
mv ../phoebus/services/scan-server/target/scan-server-*.zip       scan-server.zip
mv ../phoebus/services/alarm-server/target/alarm-server-*.zip     alarm-server.zip
#mv ../phoebus/services/alarm-logger/target/alarm-logger-*.zip     alarm-logger.zip
mv ../phoebus/services/archive-engine/target/archive-engine-*.zip archive-engine.zip


echo "============================================="
echo " Build Results ------------------------------"
echo "============================================="

ls *.zip
