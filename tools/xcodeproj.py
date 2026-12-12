#!/usr/bin/env python3
"""Writes native/VectaVJ.xcodeproj (same targets and settings as native/project.yml), so the project opens in Xcode
without installing XcodeGen. Re-run after adding or removing source files:   python3 tools/xcodeproj.py

Targets
  VectaCore    aggregate: builds Frameworks/VectaCore.xcframework from the Rust crate when it is missing
  VectaVJKit   framework: everything in Shared/ (Swift, Metal, C++), resources from Shared/Resources
  VectaVJAU    AUv3 app extension (AUv3/)
  VectaVJSend  AUv3 effect 'Vektur VJ Send' (Send/): sends a host channel to a Vektur VJ layer; no VectaVJKit
  VectaVJ      the app (App/), embeds VectaVJKit, VectaVJAU and VectaVJSend
"""
import hashlib
import re
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'native')
OUT = os.path.join(ROOT, 'VectaVJ.xcodeproj')


def uid(*key):
    return hashlib.md5('/'.join(key).encode()).hexdigest()[:24].upper()


def q(v):
    """pbxproj string quoting."""
    v = str(v)
    if re.fullmatch(r'[A-Za-z0-9_./]+', v):
        return v
    return '"' + v.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n') + '"'


FILETYPES = {
    'swift': 'sourcecode.swift', 'metal': 'sourcecode.metal', 'cpp': 'sourcecode.cpp.cpp', 'mm': 'sourcecode.cpp.objcpp',
    'h': 'sourcecode.c.h', 'hpp': 'sourcecode.cpp.h', 'ttf': 'file', 'txt': 'text', 'js': 'sourcecode.javascript', 'xcprivacy': 'text.xml', 'png': 'image.png',
    'plist': 'text.plist.xml', 'entitlements': 'text.plist.entitlements', 'xcassets': 'folder.assetcatalog',
    'modulemap': 'sourcecode.module-map', 'xcframework': 'wrapper.xcframework', 'sh': 'text.script.sh',
}

objects = {}   # id -> (isa, dict)


def obj(oid, isa, **fields):
    objects[oid] = (isa, fields)
    return oid


# ---------------------------------------------------------------- files & groups

def list_files(rel, exclude=()):
    out = []
    base = os.path.join(ROOT, rel)
    for dp, dns, fns in os.walk(base):
        dns[:] = sorted(d for d in dns if not d.startswith('.'))
        r = os.path.relpath(dp, ROOT)
        if any(r == e or r.startswith(e + '/') for e in exclude):
            dns[:] = []
            continue
        if r.endswith('.xcassets'):
            dns[:] = []
            continue
        for d in list(dns):
            if d.endswith('.xcassets'):
                out.append(os.path.join(r, d))
        for f in sorted(fns):
            if f.startswith('.'):
                continue
            out.append(os.path.join(r, f))
    return sorted(set(out))


groups = {}       # rel path -> group id
group_children = {}
file_refs = {}    # rel path -> file ref id


def group_for(rel_dir):
    if rel_dir in groups:
        return groups[rel_dir]
    gid = uid('group', rel_dir)
    groups[rel_dir] = gid
    group_children[gid] = []
    parent = os.path.dirname(rel_dir)
    if parent:
        group_children[group_for(parent)].append(gid)
    else:
        group_children[MAIN].append(gid)
    return gid


def file_ref(rel):
    if rel in file_refs:
        return file_refs[rel]
    ext = rel.rsplit('.', 1)[-1]
    fid = uid('file', rel)
    obj(fid, 'PBXFileReference', lastKnownFileType=q(FILETYPES.get(ext, 'file')), path=q(os.path.basename(rel)), sourceTree='"<group>"')
    file_refs[rel] = fid
    d = os.path.dirname(rel)
    group_children[group_for(d) if d else MAIN].append(fid)
    return fid


MAIN = uid('mainGroup')
group_children[MAIN] = []
PRODUCTS = uid('group', 'Products')
group_children[PRODUCTS] = []
FRAMEWORKS_GROUP = uid('group', 'Frameworks (linked)')
group_children[FRAMEWORKS_GROUP] = []

sdk_refs = {}


def sdk_framework(name):
    if name in sdk_refs:
        return sdk_refs[name]
    fid = uid('sdk', name)
    obj(fid, 'PBXFileReference', lastKnownFileType='wrapper.framework', name=name + '.framework',
        path='System/Library/Frameworks/' + name + '.framework', sourceTree='SDKROOT')
    sdk_refs[name] = fid
    group_children[FRAMEWORKS_GROUP].append(fid)
    return fid


XCFW = uid('file', 'Frameworks/VectaCore.xcframework')
obj(XCFW, 'PBXFileReference', lastKnownFileType='wrapper.xcframework', path='Frameworks/VectaCore.xcframework', sourceTree='"<group>"')
group_children[FRAMEWORKS_GROUP].append(XCFW)


def product(name, ftype, path):
    pid = uid('product', name)
    obj(pid, 'PBXFileReference', explicitFileType=ftype, includeInIndex='0', path=path, sourceTree='BUILT_PRODUCTS_DIR')
    group_children[PRODUCTS].append(pid)
    return pid


# ---------------------------------------------------------------- build phases

def build_file(phase_key, fid, settings=None):
    bid = uid('buildfile', phase_key, fid)
    f = {'fileRef': fid}
    if settings:
        f['settings'] = settings
    obj(bid, 'PBXBuildFile', **f)
    return bid


def phase(isa, target, key, files, **extra):
    pid = uid('phase', target, isa, key)
    obj(pid, isa, buildActionMask='2147483647', files=files, runOnlyForDeploymentPostprocessing='0', **extra)
    return pid


def config_list(owner, debug, release):
    d = obj(uid('config', owner, 'Debug'), 'XCBuildConfiguration', buildSettings=debug, name='Debug')
    r = obj(uid('config', owner, 'Release'), 'XCBuildConfiguration', buildSettings=release, name='Release')
    return obj(uid('configlist', owner), 'XCConfigurationList', buildConfigurations=[d, r],
               defaultConfigurationIsVisible='0', defaultConfigurationName='Release')


# ---------------------------------------------------------------- sources

kit_files = list_files('Shared', exclude=('Shared/DSP/tests', 'Shared/CBridge', 'Shared/Resources'))
kit_res = list_files('Shared/Resources')
bridge_files = list_files('Shared/CBridge')
app_files = list_files('App')
au_files = list_files('AUv3')
send_files = list_files('Send')
unit_files = list_files('Tests/Unit')
ui_files = list_files('Tests/UI')
tool_files = ['VectaCore/build-ios.sh', 'project.yml']

for f in kit_files + kit_res + bridge_files + app_files + au_files + send_files + unit_files + ui_files + tool_files:
    file_ref(f)

SRC_EXT = ('swift', 'metal', 'cpp', 'mm', 'c', 'm')


def sources(files):
    return [f for f in files if f.rsplit('.', 1)[-1] in SRC_EXT]


def resources(files, skip=('plist', 'entitlements', 'h')):
    return [f for f in files if f.rsplit('.', 1)[-1] not in SRC_EXT + skip]


# products
P_KIT = product('VectaVJKit', 'wrapper.framework', 'VectaVJKit.framework')
P_AU = product('VectaVJAU', '"wrapper.app-extension"', 'VectaVJAU.appex')
P_SEND = product('VectaVJSend', '"wrapper.app-extension"', 'VectaVJSend.appex')
P_APP = product('VectaVJ', 'wrapper.application', 'VectaVJ.app')
P_UT = product('VectaVJTests', 'wrapper.cfbundle', 'VectaVJTests.xctest')
P_UIT = product('VectaVJUITests', 'wrapper.cfbundle', 'VectaVJUITests.xctest')

# ---------------------------------------------------------------- settings

COMMON_PROJECT = {
    'ALWAYS_SEARCH_USER_PATHS': 'NO', 'CLANG_ANALYZER_NONNULL': 'YES', 'CLANG_CXX_LANGUAGE_STANDARD': '"c++17"',
    'CLANG_CXX_LIBRARY': '"libc++"', 'CLANG_ENABLE_MODULES': 'YES', 'CLANG_ENABLE_OBJC_ARC': 'YES',
    'CLANG_WARN_DOCUMENTATION_COMMENTS': 'NO', 'CODE_SIGN_STYLE': 'Automatic', 'COPY_PHASE_STRIP': 'NO',
    'CURRENT_PROJECT_VERSION': '1', 'DEVELOPMENT_TEAM': '""', 'ENABLE_STRICT_OBJC_MSGSEND': 'YES',
    'ENABLE_USER_SCRIPT_SANDBOXING': 'NO', 'GCC_C_LANGUAGE_STANDARD': 'gnu11', 'GCC_NO_COMMON_BLOCKS': 'YES',
    'IPHONEOS_DEPLOYMENT_TARGET': '17.0', 'MARKETING_VERSION': '1.0.0', 'MTL_FAST_MATH': 'YES', 'SDKROOT': 'iphoneos',
    'SUPPORTS_MACCATALYST': 'NO', 'SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD': 'YES', 'SUPPORTED_PLATFORMS': '"iphoneos iphonesimulator"', 'SWIFT_VERSION': '5.0',
    'TARGETED_DEVICE_FAMILY': '2', 'VERSIONING_SYSTEM': '"apple-generic"',
    # the Rust core is built for Apple-silicon simulators only (arm64); Intel simulator slices can't link it
    '"EXCLUDED_ARCHS[sdk=iphonesimulator*]"': 'x86_64',
}
DEBUG_PROJECT = dict(COMMON_PROJECT, **{
    'DEBUG_INFORMATION_FORMAT': 'dwarf', 'ENABLE_TESTABILITY': 'YES', 'GCC_DYNAMIC_NO_PIC': 'NO', 'GCC_OPTIMIZATION_LEVEL': '0',
    'GCC_PREPROCESSOR_DEFINITIONS': '("DEBUG=1", "$(inherited)")', 'MTL_ENABLE_DEBUG_INFO': 'INCLUDE_SOURCE',
    'ONLY_ACTIVE_ARCH': 'YES', 'SWIFT_ACTIVE_COMPILATION_CONDITIONS': 'DEBUG', 'SWIFT_OPTIMIZATION_LEVEL': '"-Onone"',
})
RELEASE_PROJECT = dict(COMMON_PROJECT, **{
    'DEBUG_INFORMATION_FORMAT': '"dwarf-with-dsym"', 'ENABLE_NS_ASSERTIONS': 'NO', 'MTL_ENABLE_DEBUG_INFO': 'NO',
    'SWIFT_COMPILATION_MODE': 'wholemodule', 'SWIFT_OPTIMIZATION_LEVEL': '"-O"', 'VALIDATE_PRODUCT': 'YES',
})

INCLUDES = {'SWIFT_INCLUDE_PATHS': '"$(SRCROOT)/Shared/CBridge"',
            'HEADER_SEARCH_PATHS': '("$(SRCROOT)/Shared/DSP", "$(SRCROOT)/VectaCore/include")'}

KIT = dict(INCLUDES, **{
    'PRODUCT_NAME': '"$(TARGET_NAME)"', 'PRODUCT_BUNDLE_IDENTIFIER': 'com.dreammusictemple.vekturvj.kit',
    'GENERATE_INFOPLIST_FILE': 'YES', 'DEFINES_MODULE': 'YES', 'APPLICATION_EXTENSION_API_ONLY': 'YES', 'SKIP_INSTALL': 'YES',
    'DYLIB_INSTALL_NAME_BASE': '"@rpath"', 'DYLIB_COMPATIBILITY_VERSION': '1', 'DYLIB_CURRENT_VERSION': '1',
    'INSTALL_PATH': '"$(LOCAL_LIBRARY_DIR)/Frameworks"',
    'LD_RUNPATH_SEARCH_PATHS': '("$(inherited)", "@executable_path/Frameworks", "@loader_path/Frameworks")',
    'MTL_LANGUAGE_REVISION': 'Metal30', 'OTHER_LDFLAGS': '"-lc++"', 'CODE_SIGN_IDENTITY': '""',
})
AU = dict(INCLUDES, **{
    'PRODUCT_NAME': 'VectaVJAU', 'PRODUCT_BUNDLE_IDENTIFIER': 'com.dreammusictemple.vekturvj.auv3', 'PROVISIONING_PROFILE_SPECIFIER': '"$(VJ_AU_PROFILE)"',
    'INFOPLIST_FILE': 'AUv3/Info.plist', 'CODE_SIGN_ENTITLEMENTS': 'AUv3/VectaVJAU.entitlements',
    'SWIFT_OBJC_BRIDGING_HEADER': '"AUv3/VectaVJAU-Bridging-Header.h"', 'APPLICATION_EXTENSION_API_ONLY': 'YES',
    'SKIP_INSTALL': 'YES',
    'LD_RUNPATH_SEARCH_PATHS': '("$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks")',
})
SEND = {
    'PRODUCT_NAME': 'VectaVJSend', 'PRODUCT_BUNDLE_IDENTIFIER': 'com.dreammusictemple.vekturvj.send', 'PROVISIONING_PROFILE_SPECIFIER': '"$(VJ_SEND_PROFILE)"',
    'INFOPLIST_FILE': 'Send/Info.plist', 'CODE_SIGN_ENTITLEMENTS': 'Send/VJSend.entitlements',
    'SWIFT_OBJC_BRIDGING_HEADER': '"Send/VJSend-Bridging-Header.h"', 'APPLICATION_EXTENSION_API_ONLY': 'YES',
    'HEADER_SEARCH_PATHS': '("$(SRCROOT)/Shared/DSP")', 'SKIP_INSTALL': 'YES',
    'LD_RUNPATH_SEARCH_PATHS': '("$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks")',
}
APP = dict(INCLUDES, **{
    'PRODUCT_NAME': 'VectaVJ', 'PRODUCT_BUNDLE_IDENTIFIER': 'com.dreammusictemple.vekturvj', 'PROVISIONING_PROFILE_SPECIFIER': '"$(VJ_APP_PROFILE)"',
    'INFOPLIST_FILE': 'App/Info.plist', 'CODE_SIGN_ENTITLEMENTS': 'App/VectaVJ.entitlements',
    'ASSETCATALOG_COMPILER_APPICON_NAME': 'AppIcon',
    'LD_RUNPATH_SEARCH_PATHS': '("$(inherited)", "@executable_path/Frameworks")',
})

# test bundles (simulator only: never part of the archive)
UNIT = dict(INCLUDES, **{
    'PRODUCT_NAME': '"$(TARGET_NAME)"', 'PRODUCT_BUNDLE_IDENTIFIER': 'com.dreammusictemple.vekturvj.tests', 'GENERATE_INFOPLIST_FILE': 'YES',
    'TEST_HOST': '"$(BUILT_PRODUCTS_DIR)/VectaVJ.app/VectaVJ"', 'BUNDLE_LOADER': '"$(TEST_HOST)"', 'SKIP_INSTALL': 'YES',
    'LD_RUNPATH_SEARCH_PATHS': '("$(inherited)", "@executable_path/Frameworks", "@loader_path/Frameworks")',
})
UITEST = {
    'PRODUCT_NAME': '"$(TARGET_NAME)"', 'PRODUCT_BUNDLE_IDENTIFIER': 'com.dreammusictemple.vekturvj.uitests', 'GENERATE_INFOPLIST_FILE': 'YES',
    'TEST_TARGET_NAME': 'VectaVJ', 'SKIP_INSTALL': 'YES',
    'LD_RUNPATH_SEARCH_PATHS': '("$(inherited)", "@executable_path/Frameworks", "@loader_path/Frameworks")',
}

# ---------------------------------------------------------------- targets

def native_target(name, prod, ptype, phases, deps, settings):
    tid = uid('target', name)
    obj(tid, 'PBXNativeTarget', buildConfigurationList=config_list(name, settings, settings), buildPhases=phases,
        buildRules=[], dependencies=deps, name=name, productName=name, productReference=prod, productType=q(ptype))
    return tid


def dependency(on_target, name, owner):
    proxy = obj(uid('proxy', name, owner), 'PBXContainerItemProxy', containerPortal=uid('project'), proxyType='1',
                remoteGlobalIDString=on_target, remoteInfo=name)
    return obj(uid('dep', name, owner), 'PBXTargetDependency', target=on_target, targetProxy=proxy)


# aggregate: Rust → xcframework
CORE = uid('target', 'VectaCore')
script = ('if [ ! -d "$SRCROOT/Frameworks/VectaCore.xcframework" ] || [ -n "$(find "$SRCROOT/VectaCore/src" -newer '
          '"$SRCROOT/Frameworks/VectaCore.xcframework/Info.plist" -name \'*.rs\' 2>/dev/null)" ]; then\n'
          '  export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"\n'
          '  if ! command -v cargo >/dev/null; then echo "error: Rust is needed once to build VectaCore: '
          'curl https://sh.rustup.rs -sSf | sh" ; exit 1; fi\n'
          '  "$SRCROOT/VectaCore/build-ios.sh"\nfi\n')
core_phase = obj(uid('phase', 'VectaCore', 'script'), 'PBXShellScriptBuildPhase', buildActionMask='2147483647', files=[],
                 inputPaths=[], name=q('Build VectaCore.xcframework (Rust)'), outputPaths=[], runOnlyForDeploymentPostprocessing='0',
                 shellPath='/bin/sh', shellScript=q(script), showEnvVarsInLog='0', alwaysOutOfDate='1')
obj(CORE, 'PBXAggregateTarget', buildConfigurationList=config_list('VectaCore', {'PRODUCT_NAME': '"$(TARGET_NAME)"'},
                                                                  {'PRODUCT_NAME': '"$(TARGET_NAME)"'}),
    buildPhases=[core_phase], dependencies=[], name='VectaCore', productName='VectaCore')

KIT_T = uid('target', 'VectaVJKit')
AU_T = uid('target', 'VectaVJAU')
SEND_T = uid('target', 'VectaVJSend')
APP_T = uid('target', 'VectaVJ')

kit_phases = [
    phase('PBXSourcesBuildPhase', 'kit', 'src', [build_file('kit-src', file_refs[f]) for f in sources(kit_files)]),
    phase('PBXFrameworksBuildPhase', 'kit', 'fw', [build_file('kit-fw', XCFW)] + [build_file('kit-fw', sdk_framework(n)) for n in
                                                     ('JavaScriptCore', 'CoreMIDI', 'Metal', 'MetalKit', 'AVFoundation', 'CoreText', 'CoreAudioKit')]),
    phase('PBXResourcesBuildPhase', 'kit', 'res', [build_file('kit-res', file_refs[f]) for f in resources(kit_res)]),
]
native_target('VectaVJKit', P_KIT, 'com.apple.product-type.framework', kit_phases, [dependency(CORE, 'VectaCore', 'kit')], KIT)

au_phases = [
    phase('PBXSourcesBuildPhase', 'au', 'src', [build_file('au-src', file_refs[f]) for f in sources(au_files)]),
    phase('PBXFrameworksBuildPhase', 'au', 'fw', [build_file('au-fw', P_KIT)] + [build_file('au-fw', sdk_framework(n)) for n in ('CoreAudioKit', 'AudioToolbox')]),
    phase('PBXResourcesBuildPhase', 'au', 'res', [build_file('au-res', file_refs[f]) for f in resources(au_files)]),
]
native_target('VectaVJAU', P_AU, 'com.apple.product-type.app-extension', au_phases, [dependency(KIT_T, 'VectaVJKit', 'au')], AU)

send_phases = [
    phase('PBXSourcesBuildPhase', 'send', 'src', [build_file('send-src', file_refs[f]) for f in sources(send_files)]),
    phase('PBXFrameworksBuildPhase', 'send', 'fw', [build_file('send-fw', sdk_framework(n)) for n in ('CoreAudioKit', 'AudioToolbox', 'AVFoundation')]),
    phase('PBXResourcesBuildPhase', 'send', 'res', [build_file('send-res', file_refs[f]) for f in resources(send_files)]),
]
native_target('VectaVJSend', P_SEND, 'com.apple.product-type.app-extension', send_phases, [], SEND)

embed_fw = phase('PBXCopyFilesBuildPhase', 'app', 'embedfw',
                 [build_file('app-embedfw', P_KIT, '{ATTRIBUTES = (CodeSignOnCopy, RemoveHeadersOnCopy, ); }')],
                 dstPath='""', dstSubfolderSpec='10', name=q('Embed Frameworks'))
embed_ext = phase('PBXCopyFilesBuildPhase', 'app', 'embedext',
                  [build_file('app-embedext', P_AU, '{ATTRIBUTES = (RemoveHeadersOnCopy, ); }'),
                   build_file('app-embedext', P_SEND, '{ATTRIBUTES = (RemoveHeadersOnCopy, ); }')],
                  dstPath='""', dstSubfolderSpec='13', name=q('Embed Foundation Extensions'))
app_phases = [
    phase('PBXSourcesBuildPhase', 'app', 'src', [build_file('app-src', file_refs[f]) for f in sources(app_files)]),
    phase('PBXFrameworksBuildPhase', 'app', 'fw', [build_file('app-fw', P_KIT)]),
    phase('PBXResourcesBuildPhase', 'app', 'res', [build_file('app-res', file_refs[f]) for f in resources(app_files)]),
    embed_fw, embed_ext,
]
native_target('VectaVJ', P_APP, 'com.apple.product-type.application', app_phases,
              [dependency(KIT_T, 'VectaVJKit', 'app'), dependency(AU_T, 'VectaVJAU', 'app'), dependency(SEND_T, 'VectaVJSend', 'app')], APP)

UT_T = native_target('VectaVJTests', P_UT, 'com.apple.product-type.bundle.unit-test', [
    phase('PBXSourcesBuildPhase', 'ut', 'src', [build_file('ut-src', file_refs[f]) for f in sources(unit_files)]),
    phase('PBXFrameworksBuildPhase', 'ut', 'fw', [build_file('ut-fw', P_KIT)]),
    phase('PBXResourcesBuildPhase', 'ut', 'res', []),
], [dependency(APP_T, 'VectaVJ', 'ut')], UNIT)
UIT_T = native_target('VectaVJUITests', P_UIT, 'com.apple.product-type.bundle.ui-testing', [
    phase('PBXSourcesBuildPhase', 'uit', 'src', [build_file('uit-src', file_refs[f]) for f in sources(ui_files)]),
    phase('PBXFrameworksBuildPhase', 'uit', 'fw', []),
    phase('PBXResourcesBuildPhase', 'uit', 'res', []),
], [dependency(APP_T, 'VectaVJ', 'uit')], UITEST)

# ---------------------------------------------------------------- project

group_children[MAIN] += [FRAMEWORKS_GROUP, PRODUCTS]
for rel, gid in groups.items():
    obj(gid, 'PBXGroup', children=group_children[gid], path=q(os.path.basename(rel)), sourceTree='"<group>"')
obj(MAIN, 'PBXGroup', children=group_children[MAIN], sourceTree='"<group>"')
obj(PRODUCTS, 'PBXGroup', children=group_children[PRODUCTS], name='Products', sourceTree='"<group>"')
obj(FRAMEWORKS_GROUP, 'PBXGroup', children=group_children[FRAMEWORKS_GROUP], name='Frameworks', sourceTree='"<group>"')

attrs = '{BuildIndependentTargetsInParallel = 1; LastSwiftUpdateCheck = 1500; LastUpgradeCheck = 1500; ORGANIZATIONNAME = "Dream Music Temple"; }'
obj(uid('project'), 'PBXProject', attributes=attrs,
    buildConfigurationList=config_list('project', DEBUG_PROJECT, RELEASE_PROJECT), compatibilityVersion=q('Xcode 14.0'),
    developmentRegion='en', hasScannedForEncodings='0', knownRegions=['en', 'Base'], mainGroup=MAIN,
    productRefGroup=PRODUCTS, projectDirPath='""', projectRoot='""', targets=[APP_T, AU_T, SEND_T, KIT_T, CORE, UT_T, UIT_T])

# ---------------------------------------------------------------- write


def fmt(v, ind):
    if isinstance(v, list):
        return '(\n' + ''.join('\t' * (ind + 1) + fmt(x, ind + 1) + ',\n' for x in v) + '\t' * ind + ')'
    if isinstance(v, dict):
        return '{\n' + ''.join('\t' * (ind + 1) + f'{k} = {fmt(x, ind + 1)};\n' for k, x in sorted(v.items())) + '\t' * ind + '}'
    return str(v)


lines = ['// !$*UTF8*$!', '{', '\tarchiveVersion = 1;', '\tclasses = {', '\t};', '\tobjectVersion = 56;', '\tobjects = {', '']
by_isa = {}
for oid, (isa, f) in objects.items():
    by_isa.setdefault(isa, []).append((oid, f))
for isa in sorted(by_isa):
    lines.append(f'/* Begin {isa} section */')
    for oid, f in sorted(by_isa[isa]):
        body = dict(f)
        lines.append(f'\t\t{oid} = {{isa = {isa}; ' + ' '.join(f'{k} = {fmt(v, 2)};' for k, v in body.items()) + '};'
                     if all(not isinstance(v, (list, dict)) for v in body.values()) else
                     f'\t\t{oid} = ' + fmt(dict(body, isa=isa), 2) + ';')
    lines.append(f'/* End {isa} section */')
    lines.append('')
lines += ['\t};', f'\trootObject = {uid("project")};', '}', '']

os.makedirs(os.path.join(OUT, 'xcshareddata', 'xcschemes'), exist_ok=True)
with open(os.path.join(OUT, 'project.pbxproj'), 'w') as fh:
    fh.write('\n'.join(lines))
os.makedirs(os.path.join(OUT, 'project.xcworkspace', 'xcshareddata'), exist_ok=True)
with open(os.path.join(OUT, 'project.xcworkspace', 'contents.xcworkspacedata'), 'w') as fh:
    fh.write('<?xml version="1.0" encoding="UTF-8"?>\n<Workspace\n   version = "1.0">\n   <FileRef\n      location = "self:">\n   </FileRef>\n</Workspace>\n')


def ref(tid, name, product_name):
    return (f'<BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{tid}" '
            f'BuildableName = "{product_name}" BlueprintName = "{name}" ReferencedContainer = "container:VectaVJ.xcodeproj"></BuildableReference>')


scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1500" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            {ref(APP_T, "VectaVJ", "VectaVJ.app")}
         </BuildActionEntry>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            {ref(AU_T, "VectaVJAU", "VectaVJAU.appex")}
         </BuildActionEntry>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            {ref(SEND_T, "VectaVJSend", "VectaVJSend.appex")}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference skipped = "NO" parallelizable = "NO">
            {ref(UT_T, "VectaVJTests", "VectaVJTests.xctest")}
         </TestableReference>
         <TestableReference skipped = "NO" parallelizable = "NO">
            {ref(UIT_T, "VectaVJUITests", "VectaVJUITests.xctest")}
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         {ref(APP_T, "VectaVJ", "VectaVJ.app")}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         {ref(APP_T, "VectaVJ", "VectaVJ.app")}
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
'''
with open(os.path.join(OUT, 'xcshareddata', 'xcschemes', 'VectaVJ.xcscheme'), 'w') as fh:
    fh.write(scheme)
print(f'wrote {os.path.relpath(OUT)}: {len(objects)} objects, {len(sources(kit_files))} framework sources, '
      f'{len(resources(kit_res))} framework resources')
