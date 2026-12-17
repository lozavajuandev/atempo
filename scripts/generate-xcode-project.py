#!/usr/bin/env python3
"""Regenerate the dependency-free Xcode project from the shared Swift sources."""
from pathlib import Path
import hashlib

root = Path(__file__).resolve().parent.parent
project_dir = root / 'Atempo.xcodeproj'
project_dir.mkdir(exist_ok=True)
objects = []

def uid(name):
    return hashlib.sha1(name.encode()).hexdigest()[:24].upper()

def obj(name, body):
    objects.append(f'{uid(name)} = {{ {body} }};')
    return uid(name)

def source_group(target):
    refs, builds = [], []
    for path in sorted((root / 'Sources' / target).glob('*.swift')):
        relative = str(path.relative_to(root))
        ref = obj(relative, f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{relative}"; sourceTree = SOURCE_ROOT;')
        refs.append(ref)
        builds.append(obj(relative + 'build', f'isa = PBXBuildFile; fileRef = {ref};'))
    if target == 'AtempoWidgets':
        for name in ['Appearance', 'WidgetFace', 'MountainArt']:
            ref = uid(f'Sources/Atempo/{name}.swift')
            builds.append(obj(name + 'widgetbuild', f'isa = PBXBuildFile; fileRef = {ref};'))
    group = obj(target + 'group', 'isa = PBXGroup; children = (' + ','.join(refs) + f'); name = {target}; sourceTree = "<group>";')
    phase = obj(target + 'sources', 'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (' + ','.join(builds) + '); runOnlyForDeploymentPostprocessing = 0;')
    return group, phase

app_group, app_sources = source_group('Atempo')
core_group, core_sources = source_group('AtempoCore')
widget_group, widget_sources = source_group('AtempoWidgets')
widget_ref = obj('widgetref', 'isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; path = AtempoWidgets.appex; sourceTree = BUILT_PRODUCTS_DIR;')
widget_build = obj('widgetbuild', f'isa = PBXBuildFile; fileRef = {widget_ref}; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy,CodeSignOnCopy,);}};')
embed = obj('embed', f'isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = ({widget_build}); name = "Embed App Extensions"; runOnlyForDeploymentPostprocessing = 0;')
app_ref = obj('appref', 'isa = PBXFileReference; explicitFileType = wrapper.application; path = Atempo.app; sourceTree = BUILT_PRODUCTS_DIR;')
core_ref = obj('coreref', 'isa = PBXFileReference; explicitFileType = archive.ar; path = libAtempoCore.a; sourceTree = BUILT_PRODUCTS_DIR;')
icon_ref = obj('iconref', 'isa = PBXFileReference; lastKnownFileType = image.icns; path = Resources/AtempoIcon.icns; sourceTree = SOURCE_ROOT;')
icon_build = obj('iconbuild', f'isa = PBXBuildFile; fileRef = {icon_ref};')
olive_ref = obj('olive', 'isa = PBXFileReference; lastKnownFileType = file; path = Resources/Olive.webp; sourceTree = SOURCE_ROOT;')
olive_build = obj('olivebuild', f'isa = PBXBuildFile; fileRef = {olive_ref};')
breeze_ref = obj('breeze', 'isa = PBXFileReference; lastKnownFileType = file; path = Resources/OliveBreeze.mp4; sourceTree = SOURCE_ROOT;')
breeze_build = obj('breezebuild', f'isa = PBXBuildFile; fileRef = {breeze_ref};')
license_ref = obj('license', 'isa = PBXFileReference; lastKnownFileType = text; path = LICENSE; sourceTree = SOURCE_ROOT;')
license_build = obj('licensebuild', f'isa = PBXBuildFile; fileRef = {license_ref};')
resources = obj('resources', f'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ({icon_build},{olive_build},{breeze_build},{license_build}); runOnlyForDeploymentPostprocessing = 0;')
core_build = obj('corebuild', f'isa = PBXBuildFile; fileRef = {core_ref};')
frameworks = obj('frameworks', f'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ({core_build}); runOnlyForDeploymentPostprocessing = 0;')
products = obj('products', f'isa = PBXGroup; children = ({app_ref},{core_ref},{widget_ref}); name = Products; sourceTree = "<group>";')
group = obj('group', f'isa = PBXGroup; children = ({app_group},{core_group},{widget_group},{icon_ref},{olive_ref},{breeze_ref},{license_ref},{products}); sourceTree = "<group>";')

def configurations(name, settings):
    refs = []
    for mode in ['Debug', 'Release']:
        base = 'MACOSX_DEPLOYMENT_TARGET = 14.0; SDKROOT = macosx; SWIFT_VERSION = 5.0; CLANG_ENABLE_MODULES = YES; '
        if mode == 'Debug': base += 'SWIFT_OPTIMIZATION_LEVEL = "-Onone"; SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG; '
        else: base += 'SWIFT_OPTIMIZATION_LEVEL = "-O"; '
        if name == 'widgets':
            base = base.replace('SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;', '')
            conditions = 'DEBUG WIDGET_EXTENSION' if mode == 'Debug' else 'WIDGET_EXTENSION'
            base += f'SWIFT_ACTIVE_COMPILATION_CONDITIONS = "{conditions}"; '
        refs.append(obj(name + mode, f'isa = XCBuildConfiguration; buildSettings = {{ {base}{settings} }}; name = {mode};'))
    return obj(name + 'list', 'isa = XCConfigurationList; buildConfigurations = (' + ','.join(refs) + '); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')

project_configs = configurations('project', '')
app_configs = configurations('app', 'CODE_SIGN_STYLE = Automatic; PRODUCT_BUNDLE_IDENTIFIER = org.atempo.Atempo; PRODUCT_NAME = Atempo; INFOPLIST_FILE = Resources/Info.plist; CODE_SIGN_ENTITLEMENTS = Resources/Atempo.entitlements; ENABLE_HARDENED_RUNTIME = YES; ENABLE_APP_SANDBOX = NO; ')
core_configs = configurations('core', 'PRODUCT_NAME = AtempoCore; DEFINES_MODULE = YES; SKIP_INSTALL = YES; SWIFT_INSTALL_OBJC_HEADER = NO; ')
core_target = obj('coretarget', f'isa = PBXNativeTarget; buildConfigurationList = {core_configs}; buildPhases = ({core_sources}); buildRules = (); dependencies = (); name = AtempoCore; productName = AtempoCore; productReference = {core_ref}; productType = "com.apple.product-type.library.static";')
proxy = obj('proxy', f'isa = PBXContainerItemProxy; containerPortal = {uid("project")}; proxyType = 1; remoteGlobalIDString = {core_target}; remoteInfo = AtempoCore;')
dependency = obj('dependency', f'isa = PBXTargetDependency; target = {core_target}; targetProxy = {proxy};')
widget_configs = configurations('widgets', 'CODE_SIGN_STYLE = Automatic; PRODUCT_BUNDLE_IDENTIFIER = org.atempo.Atempo.widgets; PRODUCT_NAME = AtempoWidgets; INFOPLIST_FILE = Resources/WidgetInfo.plist; CODE_SIGN_ENTITLEMENTS = Resources/Widget.entitlements; APPLICATION_EXTENSION_API_ONLY = YES; SKIP_INSTALL = YES; ENABLE_APP_SANDBOX = YES; ENABLE_HARDENED_RUNTIME = YES; ')
widget_target = obj('widgettarget', f'isa = PBXNativeTarget; buildConfigurationList = {widget_configs}; buildPhases = ({widget_sources}); buildRules = (); dependencies = (); name = AtempoWidgets; productName = AtempoWidgets; productReference = {widget_ref}; productType = "com.apple.product-type.app-extension";')
widget_proxy = obj('widgetproxy', f'isa = PBXContainerItemProxy; containerPortal = {uid("project")}; proxyType = 1; remoteGlobalIDString = {widget_target}; remoteInfo = AtempoWidgets;')
widget_dep = obj('widgetdependency', f'isa = PBXTargetDependency; target = {widget_target}; targetProxy = {widget_proxy};')
target = obj('target', f'isa = PBXNativeTarget; buildConfigurationList = {app_configs}; buildPhases = ({app_sources},{frameworks},{resources},{embed}); buildRules = (); dependencies = ({dependency},{widget_dep}); name = Atempo; productName = Atempo; productReference = {app_ref}; productType = "com.apple.product-type.application";')
project = obj('project', f'isa = PBXProject; attributes = {{ LastUpgradeCheck = 1600; }}; buildConfigurationList = {project_configs}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en,Base); mainGroup = {group}; productRefGroup = {products}; projectDirPath = ""; projectRoot = ""; targets = ({target},{core_target},{widget_target});')
(project_dir / 'project.pbxproj').write_text('// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n' + '\n'.join(objects) + f'\n}}; rootObject = {project}; }}\n')
