"""Use Xcode's archive action to sign and package a prelinked macOS executable."""
import plistlib
import re
import subprocess


def archive(app, entitlements, output, team):
    if not re.fullmatch(r"[A-Z0-9]{10}", team):
        raise ValueError("Set RK_TEAM_ID to the ten-character Apple Developer team ID.")
    source = app.parent
    project = source / "RattlePackage.xcodeproj"
    project.mkdir()
    contents = app / "Contents"
    plist = plistlib.loads((contents / "Info.plist").read_bytes())
    name = plist["CFBundleExecutable"]
    contents.rename(source / "Payload")
    objects = {}

    def add(kind, **fields):
        key = f"{len(objects)+1:024X}"
        objects[key] = dict(isa=kind, **fields)
        return key

    def configurations(settings):
        config = add("XCBuildConfiguration", name="Release", buildSettings=settings)
        return add("XCConfigurationList", buildConfigurations=[config],
                   defaultConfigurationIsVisible="0", defaultConfigurationName="Release")

    # Xcode embeds and signs the native adapter with the selected app identity.
    # Let Xcode process Info.plist, provision, sign and produce the archive itself.
    product = add("PBXFileReference", explicitFileType="wrapper.application",
                  path=app.name, sourceTree="BUILT_PRODUCTS_DIR")
    runtime = add("PBXFileReference", explicitFileType="compiled.mach-o.dylib",
                  path="Payload/Frameworks/libRattleKit.dylib", sourceTree="SOURCE_ROOT")
    library = add("PBXBuildFile", fileRef=runtime, settings={"ATTRIBUTES": ["CodeSignOnCopy"]})
    embed = add("PBXCopyFilesBuildPhase", name="Embed RattleKit", dstSubfolderSpec=10, dstPath="",
                files=[library], buildActionMask="2147483647", runOnlyForDeploymentPostprocessing="0")
    group = add("PBXGroup", children=[product, runtime], sourceTree="<group>")
    files = ["MacOS/" + name] + ["Resources/" + f.name for f in sorted((source / "Payload/Resources").iterdir())]
    phase = add("PBXShellScriptBuildPhase", files=[], buildActionMask="2147483647",
                inputPaths=["$(SRCROOT)/Payload/" + path for path in files],
                outputPaths=["$(TARGET_BUILD_DIR)/$(CONTENTS_FOLDER_PATH)/" + path for path in files],
                runOnlyForDeploymentPostprocessing="0", shellPath="/bin/bash",
                shellScript="""set -eu
for ((i=0; i<SCRIPT_INPUT_FILE_COUNT; i++)); do
  src=SCRIPT_INPUT_FILE_$i
  dst=SCRIPT_OUTPUT_FILE_$i
  /bin/cp -p "${!src}" "${!dst}"
done
""")
    settings = dict(PRODUCT_NAME=name, PRODUCT_BUNDLE_IDENTIFIER=plist["CFBundleIdentifier"],
                    ALWAYS_SEARCH_USER_PATHS="NO", SDKROOT="macosx", MACOSX_DEPLOYMENT_TARGET=plist["LSMinimumSystemVersion"],
                    SUPPORTED_PLATFORMS="macosx", ARCHS="arm64", ONLY_ACTIVE_ARCH="NO",
                    INFOPLIST_FILE="Payload/Info.plist", CODE_SIGN_ENTITLEMENTS=entitlements.name,
                    CODE_SIGN_STYLE="Automatic", DEVELOPMENT_TEAM=team, ENABLE_HARDENED_RUNTIME="YES",
                    ENABLE_APP_SANDBOX="YES", ENABLE_USER_SCRIPT_SANDBOXING="YES",
                    SKIP_INSTALL="NO", INSTALL_PATH="/Applications", COPY_PHASE_STRIP="NO",
                    DEBUG_INFORMATION_FORMAT="dwarf", DEPLOYMENT_POSTPROCESSING="NO")
    target = add("PBXNativeTarget", name="RattlePackage", productName=name, productReference=product,
                 productType="com.apple.product-type.application", buildPhases=[phase, embed],
                 dependencies=[], buildRules=[], buildConfigurationList=configurations(settings))
    root = add("PBXProject", mainGroup=group, targets=[target], developmentRegion="en",
               knownRegions=plist["CFBundleLocalizations"], compatibilityVersion="Xcode 14.0",
               buildConfigurationList=configurations({}), attributes={"BuildIndependentTargetsInParallel": "YES"})
    (project / "project.pbxproj").write_bytes(plistlib.dumps(
        dict(archiveVersion="1", classes={}, objectVersion="56", objects=objects, rootObject=root)))
    dest = output / (name + ".xcarchive")
    subprocess.run(["xcodebuild", "-quiet", "-project", project, "-scheme", "RattlePackage",
                    "-configuration", "Release", "-destination", "generic/platform=macOS",
                    "-derivedDataPath", source / "DerivedData", "-archivePath", dest,
                    "-allowProvisioningUpdates", "archive"], check=True)
    signed = dest / "Products/Applications" / app.name
    subprocess.run(["codesign", "--verify", "--strict", signed], check=True)
    actual = plistlib.loads(subprocess.check_output(
        ["codesign", "-d", "--entitlements", "-", "--xml", signed]))
    expected = plistlib.loads(entitlements.read_bytes())
    if not all(actual.get(key) == value for key, value in expected.items()):
        raise ValueError("Archive is missing requested entitlements.")
    options = dict(method="app-store-connect", destination="export", signingStyle="automatic",
                   teamID=team, manageAppVersionAndBuildNumber=False, uploadSymbols=False)
    (output / "ExportOptions.plist").write_bytes(plistlib.dumps(options))
    print(dest)
