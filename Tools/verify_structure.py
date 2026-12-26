# -*- coding: utf-8 -*-
"""Phase 8 structure and compliance verifier (Windows/Mac cross-platform)."""
import json
import os
import plistlib
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
errors = []
checks = 0

def check(condition, message):
    global checks
    checks += 1
    if not condition:
        errors.append(message)

APPLE_ONLY = ('UIKit', 'SwiftUI', 'SpriteKit', 'AVFoundation', 'Metal', 'AppKit', 'CoreGraphics')

for pkg in ('SharedCore', 'Platforms/SharedPresentation'):
    src = os.path.join(ROOT, pkg, 'Sources')
    for base, _, files in os.walk(src):
        for name in files:
            if not name.endswith('.swift'):
                continue
            path = os.path.join(base, name)
            text = open(path, encoding='utf-8').read()
            for fw in APPLE_ONLY:
                check(not re.search(r'^\s*import\s+' + fw + r'\b', text, re.M),
                      f'{pkg} 不得依赖 Apple 框架 {fw}: {path}')

# 唯一正式核心约束：Python 不得实现第二套模拟引擎
for base, dirs, files in os.walk(ROOT):
    dirs[:] = [d for d in dirs if d not in ('.build', '.build_p4', '.build_p5',
                                            '.build_verify', '.workbuddy', '__pycache__')]
    for name in files:
        if name.endswith('.py') and name != 'verify_structure.py':
            path = os.path.join(base, name)
            text = open(path, encoding='utf-8').read()
            check('stepOneTick' not in text and 'def simulate(' not in text,
                  f'Python 不得实现模拟引擎: {path}')

# Data JSON 全部可解析
data_root = os.path.join(ROOT, 'Data')
for base, _, files in os.walk(data_root):
    for name in files:
        if name.endswith('.json'):
            path = os.path.join(base, name)
            try:
                json.load(open(path, encoding='utf-8'))
            except Exception as exc:
                errors.append(f'Data JSON 非法: {path} ({exc})')
            else:
                checks += 1

# Xcode 工程引用的本地文件存在
# 基准语义（2026-12-26 依 GitHub Actions 实错修正）：
#   SRCROOT = .xcodeproj 所在目录（即 proj_dir 的父目录 Platforms/iPadApp/）。
#   XCLocalSwiftPackageReference.relativePath、主组 "<group>" 文件引用均相对 SRCROOT 解析。
pbx = os.path.join(ROOT, 'Platforms', 'iPadApp', 'StarCraftPad.xcodeproj', 'project.pbxproj')
proj_dir = os.path.dirname(pbx)
srcroot = os.path.dirname(proj_dir)
pbx_text = open(pbx, encoding='utf-8').read()
ids = set(re.findall(r'^\s*(A[0-9A-F]{22})\s*(?:/\*|=\s*\{)', pbx_text, re.M))
used = set(re.findall(r'\b(A[0-9A-F]{22})\b', pbx_text))
check(used <= ids, f'pbxproj 存在未定义对象引用: {sorted(used - ids)}')
for rel in re.findall(r'relativePath = "([^"]+)"', pbx_text):
    resolved = os.path.normpath(os.path.join(srcroot, rel))
    check(os.path.exists(resolved), f'SwiftPM 本地包路径不存在: {rel} -> {resolved}')
# 主组 "<group>" 文件引用：裸文件名或含目录前缀都相对 SRCROOT；逐条校验存在性。
_group_refs = re.findall(
    r'path = ([^;]+); (?:name = [^;]+; )?sourceTree = "<group>"', pbx_text)
for rel in _group_refs:
    if rel.startswith('$(') or rel == 'StarCraftPad.app':
        continue  # 构建变量或 BUILT_PRODUCTS_DIR 产物，不做磁盘校验
    resolved = os.path.normpath(os.path.join(srcroot, rel))
    check(os.path.exists(resolved), f'Xcode 文件引用不存在: {rel} -> {resolved}')

# Apple 源文件括号配平
app_dir = os.path.join(ROOT, 'Platforms', 'iPadApp', 'StarCraftPad')
for base, _, files in os.walk(app_dir):
    for name in files:
        if name.endswith('.swift'):
            path = os.path.join(base, name)
            text = open(path, encoding='utf-8').read()
            text = re.sub(r'//.*', '', text)
            text = re.sub(r'/\*.*?\*/', '', text, flags=re.S)
            text = re.sub(r'"(?:\\.|[^"\\])*"', '""', text)
            bal = {'{': 0, '(': 0, '[': 0}
            pairs = {'}': '{', ')': '(', ']': '['}
            for ch in text:
                if ch in bal:
                    bal[ch] += 1
                elif ch in pairs:
                    bal[pairs[ch]] -= 1
            check(all(v == 0 for v in bal.values()), f'Swift 括号不平衡: {path} {bal}')

# Mac 构建就绪度：显式 Info.plist / ExportOptions.plist / 版本一致
info_match = re.search(r'(?<!\w)INFOPLIST_FILE = ([^;]+);', pbx_text)
check(info_match is not None, 'pbxproj 缺少 INFOPLIST_FILE')
check('GENERATE_INFOPLIST_FILE = NO;' in pbx_text,
      '显式 Info.plist 应关闭 GENERATE_INFOPLIST_FILE（R-18）')
if info_match:
    info_rel = info_match.group(1).strip('"')
    # INFOPLIST_FILE 相对 SRCROOT（.xcodeproj 所在目录），而非 .xcodeproj 包内部
    info_path = os.path.normpath(os.path.join(os.path.dirname(proj_dir), info_rel))
    check(os.path.exists(info_path), f'Info.plist 不存在: {info_rel}')
    if os.path.exists(info_path):
        with open(info_path, 'rb') as fh:
            info = plistlib.load(fh)
        orientations = info.get('UISupportedInterfaceOrientations', [])
        check(orientations and all('Landscape' in o for o in orientations),
              'Info.plist 未锁定横屏')
        mkt = re.search(r'MARKETING_VERSION = ([^;]+);', pbx_text)
        if mkt:
            check(info.get('CFBundleShortVersionString') == mkt.group(1).strip('"'),
                  'Info.plist 与 pbxproj MARKETING_VERSION 不一致')
export_plist = os.path.join(os.path.dirname(proj_dir), 'ExportOptions.plist')
check(os.path.exists(export_plist), 'ExportOptions.plist 缺失（MAC_BUILD_GUIDE.md）')
if os.path.exists(export_plist):
    try:
        with open(export_plist, 'rb') as fh:
            plistlib.load(fh)
        checks += 1
    except Exception as exc:
        errors.append(f'ExportOptions.plist 非法: {exc}')

# SwiftUI ForEach 无显式 id: 要求元素符合 Identifiable，防止 Mac 编译回归
hud_src = open(os.path.join(ROOT, 'Platforms', 'SharedPresentation', 'Sources',
                            'SharedPresentation', 'HUDViewModel.swift'), encoding='utf-8').read()
for type_name in ('SelectionCard', 'HUDCommand', 'HUDObjective'):
    decl = re.search(r'public struct ' + type_name + r':([^{]+)\{', hud_src)
    check(decl is not None and 'Identifiable' in decl.group(1),
          f'{type_name} 必须声明 Identifiable 以供 SwiftUI ForEach 使用')

print(f'=== STRUCTURE CHECK: {checks} checks, {len(errors)} errors ===')
for e in errors:
    print('ERROR:', e)
sys.exit(1 if errors else 0)
