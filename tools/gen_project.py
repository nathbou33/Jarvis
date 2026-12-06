#!/usr/bin/env python3
"""Generates Jarvis.xcodeproj/project.pbxproj.

The project uses Xcode 16+ "synchronized folders": every file placed in
Jarvis/, Shared/, JarvisWatch/ or JarvisWidgets/ is picked up automatically,
so this script only has to be re-run when targets or build settings change.

    python3 tools/gen_project.py
"""
import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def oid(name):
    return hashlib.md5(name.encode()).hexdigest()[:24].upper()


def q(v):
    """Quote a pbxproj string when needed."""
    s = str(v)
    if s and all(c.isalnum() or c in "._/" for c in s):
        return s
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def fmt(v, ind):
    pad = "\t" * ind
    if isinstance(v, dict):
        out = "{\n"
        for k, x in v.items():
            out += f"{pad}\t{q(k)} = {fmt(x, ind + 1)};\n"
        return out + pad + "}"
    if isinstance(v, list):
        out = "(\n"
        for x in v:
            out += f"{pad}\t{fmt(x, ind + 1)},\n"
        return out + pad + ")"
    return q(v)


O = {}  # id -> (comment, dict)


def add(name, comment, d):
    i = oid(name)
    O[i] = (comment, d)
    return i


PROJ = oid("project")

# ---------- products ----------
P_APP = add("p.app", "Jarvis.app", {"isa": "PBXFileReference", "explicitFileType": "wrapper.application", "includeInIndex": "0", "path": "Jarvis.app", "sourceTree": "BUILT_PRODUCTS_DIR"})
P_WATCH = add("p.watch", "JarvisWatch.app", {"isa": "PBXFileReference", "explicitFileType": "wrapper.application", "includeInIndex": "0", "path": "JarvisWatch.app", "sourceTree": "BUILT_PRODUCTS_DIR"})
P_WIDGET = add("p.widget", "JarvisWidgetsExtension.appex", {"isa": "PBXFileReference", "explicitFileType": "wrapper.app-extension", "includeInIndex": "0", "path": "JarvisWidgetsExtension.appex", "sourceTree": "BUILT_PRODUCTS_DIR"})

# ---------- config files (not compiled, referenced by build settings) ----------
cfg_files = ["Jarvis.entitlements", "JarvisWatch.entitlements", "JarvisWidgets.entitlements", "JarvisWidgets-Info.plist", "JarvisWatch-Info.plist"]
cfg_refs = []
for f in cfg_files:
    t = "text.plist.entitlements" if f.endswith(".entitlements") else "text.plist.xml"
    cfg_refs.append(add("cfg." + f, f, {"isa": "PBXFileReference", "lastKnownFileType": t, "path": f, "sourceTree": "<group>"}))
README = add("readme", "README.md", {"isa": "PBXFileReference", "lastKnownFileType": "net.daringfireball.markdown", "path": "README.md", "sourceTree": "<group>"})

# ---------- synchronized folders ----------
SG_APP = add("sg.app", "Jarvis", {"isa": "PBXFileSystemSynchronizedRootGroup", "path": "Jarvis", "sourceTree": "<group>"})
SG_SHARED = add("sg.shared", "Shared", {"isa": "PBXFileSystemSynchronizedRootGroup", "path": "Shared", "sourceTree": "<group>"})
SG_WATCH = add("sg.watch", "JarvisWatch", {"isa": "PBXFileSystemSynchronizedRootGroup", "path": "JarvisWatch", "sourceTree": "<group>"})
SG_WIDGET = add("sg.widget", "JarvisWidgets", {"isa": "PBXFileSystemSynchronizedRootGroup", "path": "JarvisWidgets", "sourceTree": "<group>"})

G_CONFIG = add("g.config", "Config", {"isa": "PBXGroup", "children": cfg_refs, "path": "Config", "sourceTree": "<group>"})
G_PRODUCTS = add("g.products", "Products", {"isa": "PBXGroup", "children": [P_APP, P_WATCH, P_WIDGET], "name": "Products", "sourceTree": "<group>"})
G_MAIN = add("g.main", "", {"isa": "PBXGroup", "children": [README, SG_APP, SG_SHARED, SG_WATCH, SG_WIDGET, G_CONFIG, G_PRODUCTS], "sourceTree": "<group>"})

# ---------- embedding ----------
BF_WIDGET = add("bf.widget", "JarvisWidgetsExtension.appex in Embed Foundation Extensions", {"isa": "PBXBuildFile", "fileRef": P_WIDGET, "settings": {"ATTRIBUTES": ["RemoveHeadersOnCopy"]}})
BF_WATCH = add("bf.watch", "JarvisWatch.app in Embed Watch Content", {"isa": "PBXBuildFile", "fileRef": P_WATCH})
CP_EXT = add("cp.ext", "Embed Foundation Extensions", {"isa": "PBXCopyFilesBuildPhase", "buildActionMask": "2147483647", "dstPath": "", "dstSubfolderSpec": "13", "files": [BF_WIDGET], "name": "Embed Foundation Extensions", "runOnlyForDeploymentPostprocessing": "0"})
CP_WATCH = add("cp.watch", "Embed Watch Content", {"isa": "PBXCopyFilesBuildPhase", "buildActionMask": "2147483647", "dstPath": "$(CONTENTS_FOLDER_PATH)/Watch", "dstSubfolderSpec": "16", "files": [BF_WATCH], "name": "Embed Watch Content", "runOnlyForDeploymentPostprocessing": "0"})


def phases(prefix):
    s = add(prefix + ".src", "Sources", {"isa": "PBXSourcesBuildPhase", "buildActionMask": "2147483647", "files": [], "runOnlyForDeploymentPostprocessing": "0"})
    f = add(prefix + ".fw", "Frameworks", {"isa": "PBXFrameworksBuildPhase", "buildActionMask": "2147483647", "files": [], "runOnlyForDeploymentPostprocessing": "0"})
    r = add(prefix + ".res", "Resources", {"isa": "PBXResourcesBuildPhase", "buildActionMask": "2147483647", "files": [], "runOnlyForDeploymentPostprocessing": "0"})
    return [s, f, r]


def conf_list(prefix, comment, debug, release):
    d = add(prefix + ".debug", "Debug", {"isa": "XCBuildConfiguration", "buildSettings": debug, "name": "Debug"})
    r = add(prefix + ".release", "Release", {"isa": "XCBuildConfiguration", "buildSettings": release, "name": "Release"})
    return add(prefix + ".cl", comment, {"isa": "XCConfigurationList", "buildConfigurations": [d, r], "defaultConfigurationIsVisible": "0", "defaultConfigurationName": "Release"})


# ---------- build settings ----------
common = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS": "YES",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_CXX_LANGUAGE_STANDARD": "gnu++20",
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "CLANG_ENABLE_OBJC_WEAK": "YES",
    "CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING": "YES",
    "CLANG_WARN_BOOL_CONVERSION": "YES",
    "CLANG_WARN_COMMA": "YES",
    "CLANG_WARN_CONSTANT_CONVERSION": "YES",
    "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
    "CLANG_WARN_EMPTY_BODY": "YES",
    "CLANG_WARN_ENUM_CONVERSION": "YES",
    "CLANG_WARN_INFINITE_RECURSION": "YES",
    "CLANG_WARN_INT_CONVERSION": "YES",
    "CLANG_WARN_UNREACHABLE_CODE": "YES",
    "CLANG_WARN__DUPLICATE_METHOD_MATCH": "YES",
    "COPY_PHASE_STRIP": "NO",
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "GCC_NO_COMMON_BLOCKS": "YES",
    "GCC_WARN_64_TO_32_BIT_CONVERSION": "YES",
    "GCC_WARN_ABOUT_RETURN_TYPE": "YES_ERROR",
    "GCC_WARN_UNDECLARED_SELECTOR": "YES",
    "GCC_WARN_UNINITIALIZED_AUTOS": "YES_AGGRESSIVE",
    "GCC_WARN_UNUSED_FUNCTION": "YES",
    "GCC_WARN_UNUSED_VARIABLE": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": "17.0",
    "WATCHOS_DEPLOYMENT_TARGET": "10.0",
    "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES",
    "MTL_FAST_MATH": "YES",
    # Change this to your own reverse domain if Xcode says the bundle id is taken.
    "JARVIS_BUNDLE_PREFIX": "com.nathbou33",
    "SWIFT_VERSION": "5.0",
}
proj_debug = dict(common, **{
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_TESTABILITY": "YES",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": ["DEBUG=1", "$(inherited)"],
    "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
    "ONLY_ACTIVE_ARCH": "YES",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG $(inherited)",
    "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
})
proj_release = dict(common, **{
    "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
    "ENABLE_NS_ASSERTIONS": "NO",
    "MTL_ENABLE_DEBUG_INFO": "NO",
    "SWIFT_COMPILATION_MODE": "wholemodule",
    "VALIDATE_PRODUCT": "YES",
})

health_read = "Titan lit ton poids et ta fréquence cardiaque pour adapter tes séances et suivre ta progression."
health_write = "Titan enregistre tes séances de musculation et ton poids dans l'app Santé."

app = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_ENTITLEMENTS": "Config/Jarvis.entitlements",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": "",
    "ENABLE_PREVIEWS": "YES",
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_FILE": "Config/Jarvis-Info.plist",
    "INFOPLIST_KEY_CFBundleDisplayName": "Titan",
    "INFOPLIST_KEY_NSLocalNetworkUsageDescription": "Titan connecte ton iPhone à celui de tes amis à proximité pour faire la même séance ensemble.",
    "INFOPLIST_KEY_LSApplicationCategoryType": "public.app-category.healthcare-fitness",
    "INFOPLIST_KEY_NSAppleMusicUsageDescription": "Titan lance et contrôle ta playlist de séance dans Apple Music.",
    "INFOPLIST_KEY_NSLocationWhenInUseUsageDescription": "Titan enregistre la position de ta salle pour savoir quand tu y arrives.",
    "INFOPLIST_KEY_NSLocationAlwaysAndWhenInUseUsageDescription": "Choisis « Toujours » : Titan détecte ton arrivée à la salle même fermé et te prépare ta séance (rien n'est envoyé, tout reste sur ton iPhone).",
    "INFOPLIST_KEY_NSCameraUsageDescription": "Titan utilise l'appareil photo pour lire tes records (PR) sur une photo.",
    "INFOPLIST_KEY_NSPhotoLibraryUsageDescription": "Titan lit la photo que tu choisis pour y trouver tes records, ou pour tes photos de progression.",
    "INFOPLIST_KEY_NSHealthShareUsageDescription": health_read,
    "INFOPLIST_KEY_NSHealthUpdateUsageDescription": health_write,
    "INFOPLIST_KEY_NSSupportsLiveActivities": "YES",
    "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
    "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents": "YES",
    "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
    "INFOPLIST_KEY_UIStatusBarStyle": "UIStatusBarStyleLightContent",
    "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone": "UIInterfaceOrientationPortrait",
    "INFOPLIST_KEY_UIUserInterfaceStyle": "Dark",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
    "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": "$(JARVIS_BUNDLE_PREFIX).jarvis",
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SDKROOT": "iphoneos",
    "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
    "SUPPORTS_MACCATALYST": "NO",
    "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
    "TARGETED_DEVICE_FAMILY": "1",
}
watch = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_ENTITLEMENTS": "Config/JarvisWatch.entitlements",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": "",
    "ENABLE_PREVIEWS": "YES",
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_FILE": "Config/JarvisWatch-Info.plist",
    "INFOPLIST_KEY_CFBundleDisplayName": "Titan",
    "INFOPLIST_KEY_NSHealthShareUsageDescription": health_read,
    "INFOPLIST_KEY_NSHealthUpdateUsageDescription": health_write,
    "INFOPLIST_KEY_UISupportedInterfaceOrientations": "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown",
    "INFOPLIST_KEY_WKCompanionAppBundleIdentifier": "$(JARVIS_BUNDLE_PREFIX).jarvis",
    "INFOPLIST_KEY_WKRunsIndependentlyOfCompanionApp": "NO",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
    "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": "$(JARVIS_BUNDLE_PREFIX).jarvis.watchkitapp",
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SDKROOT": "watchos",
    "SKIP_INSTALL": "YES",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
    "TARGETED_DEVICE_FAMILY": "4",
}
widget = {
    "CODE_SIGN_ENTITLEMENTS": "Config/JarvisWidgets.entitlements",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": "",
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_FILE": "Config/JarvisWidgets-Info.plist",
    "INFOPLIST_KEY_CFBundleDisplayName": "Titan",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"],
    "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": "$(JARVIS_BUNDLE_PREFIX).jarvis.widgets",
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SDKROOT": "iphoneos",
    "SKIP_INSTALL": "YES",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
    "TARGETED_DEVICE_FAMILY": "1",
}


def target(key, name, product, ptype, groups, settings, extra_phases=(), deps=()):
    cl = conf_list("t." + key, f'Build configuration list for PBXNativeTarget "{name}"', settings, dict(settings))
    return add("t." + key, name, {
        "isa": "PBXNativeTarget",
        "buildConfigurationList": cl,
        "buildPhases": phases("t." + key) + list(extra_phases),
        "buildRules": [],
        "dependencies": list(deps),
        "fileSystemSynchronizedGroups": groups,
        "name": name,
        "packageProductDependencies": [],
        "productName": name,
        "productReference": product,
        "productType": ptype,
    })


T_WIDGET = target("widget", "JarvisWidgetsExtension", P_WIDGET, "com.apple.product-type.app-extension", [SG_WIDGET, SG_SHARED], widget)
T_WATCH = target("watch", "JarvisWatch", P_WATCH, "com.apple.product-type.application", [SG_WATCH, SG_SHARED], watch)


def dep(key, tid, name):
    proxy = add("cip." + key, "PBXContainerItemProxy", {"isa": "PBXContainerItemProxy", "containerPortal": PROJ, "proxyType": "1", "remoteGlobalIDString": tid, "remoteInfo": name})
    return add("td." + key, "PBXTargetDependency", {"isa": "PBXTargetDependency", "target": tid, "targetProxy": proxy})


T_APP = target("app", "Jarvis", P_APP, "com.apple.product-type.application", [SG_APP, SG_SHARED], app,
               extra_phases=[CP_EXT, CP_WATCH], deps=[dep("widget", T_WIDGET, "JarvisWidgetsExtension"), dep("watch", T_WATCH, "JarvisWatch")])

CL_PROJ = conf_list("proj", 'Build configuration list for PBXProject "Jarvis"', proj_debug, proj_release)
O[PROJ] = ("Project object", {
    "isa": "PBXProject",
    "attributes": {
        "BuildIndependentTargetsInParallel": "1",
        "LastSwiftUpdateCheck": "1600",
        "LastUpgradeCheck": "1600",
        "TargetAttributes": {T_APP: {"CreatedOnToolsVersion": "16.0"}, T_WATCH: {"CreatedOnToolsVersion": "16.0"}, T_WIDGET: {"CreatedOnToolsVersion": "16.0"}},
    },
    "buildConfigurationList": CL_PROJ,
    "developmentRegion": "fr",
    "hasScannedForEncodings": "0",
    "knownRegions": ["fr", "en", "Base"],
    "mainGroup": G_MAIN,
    "minimizedProjectReferenceProxies": "1",
    "preferredProjectObjectVersion": "77",
    "productRefGroup": G_PRODUCTS,
    "projectDirPath": "",
    "projectRoot": "",
    "targets": [T_APP, T_WATCH, T_WIDGET],
})

# ---------- write ----------
by_isa = {}
for i, (c, d) in O.items():
    by_isa.setdefault(d["isa"], []).append((i, c, d))

out = "// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 77;\n\tobjects = {\n"
for isa in sorted(by_isa):
    out += f"\n/* Begin {isa} section */\n"
    for i, c, d in sorted(by_isa[isa]):
        cm = f" /* {c} */" if c else ""
        out += f"\t\t{i}{cm} = {fmt(d, 2)};\n"
    out += f"/* End {isa} section */\n"
out += f"\t}};\n\trootObject = {PROJ} /* Project object */;\n}}\n"

pdir = os.path.join(ROOT, "Jarvis.xcodeproj")
os.makedirs(os.path.join(pdir, "project.xcworkspace"), exist_ok=True)
with open(os.path.join(pdir, "project.pbxproj"), "w") as f:
    f.write(out)
with open(os.path.join(pdir, "project.xcworkspace", "contents.xcworkspacedata"), "w") as f:
    f.write('<?xml version="1.0" encoding="UTF-8"?>\n<Workspace\n   version = "1.0">\n   <FileRef\n      location = "self:">\n   </FileRef>\n</Workspace>\n')
print("wrote", os.path.join(pdir, "project.pbxproj"), len(O), "objects")
