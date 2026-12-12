#!/usr/bin/env python3
"""Integrate Notes into the Flutter 3.38.5 Windows runner, fail on drift.
Run from the source root after flutter create --platforms=windows --no-pub .
This never edits the Android scaffold, app ID, signing configuration or Dart code.
"""
from pathlib import Path
import shutil
import re

root=Path(__file__).resolve().parents[1]
runner=root/'windows'/'runner'
sources=root/'tool'/'windows'

def replace_once(text, before, after):
    if text.count(before)!=1:
        raise SystemExit(f'Unexpected Flutter 3.38.5 Windows runner: {before!r}')
    return text.replace(before,after,1)

def update(path, transform):
    text=path.read_text(encoding='utf-8')
    path.write_text(transform(text),encoding='utf-8')

def header(s):
    s=replace_once(s,'#include <flutter/flutter_view_controller.h>', '#include <flutter/flutter_view_controller.h>\n#include "notes_bridge.h"')
    return replace_once(s,'std::unique_ptr<flutter::FlutterViewController> flutter_controller_;','std::unique_ptr<flutter::FlutterViewController> flutter_controller_;\n  std::unique_ptr<NotesBridge> notes_bridge_;')

def cpp(s):
    s=replace_once(s,'SetChildContent(flutter_controller_->view()->GetNativeWindow());','SetChildContent(flutter_controller_->view()->GetNativeWindow());\n  notes_bridge_ = std::make_unique<NotesBridge>(flutter_controller_->engine()->messenger(), GetHandle(), flutter_controller_->view()->GetNativeWindow(), flutter_controller_->view());')
    s=replace_once(s,'void FlutterWindow::OnDestroy() {','void FlutterWindow::OnDestroy() {\n  notes_bridge_.reset();')
    return replace_once(s,'// Give Flutter, including plugins, an opportunity to handle window messages.','if (notes_bridge_) {\n    if (auto result = notes_bridge_->HandleMessage(message, wparam, lparam)) return *result;\n  }\n  // Give Flutter, including plugins, an opportunity to handle window messages.')

def cmake(s):
    s=replace_once(s,'  "flutter_window.cpp"','  "flutter_window.cpp"\n  "notes_bridge.cpp"')
    return s+'''\n# Notes Windows services and pointer-input bridge.\ntarget_compile_features(${BINARY_NAME} PRIVATE cxx_std_17)\ntarget_compile_definitions(${BINARY_NAME} PRIVATE _WIN32_WINNT=0x0A00 WINVER=0x0A00)\ntarget_compile_options(${BINARY_NAME} PRIVATE /utf-8 /bigobj)\nget_target_property(notes_definitions ${BINARY_NAME} COMPILE_DEFINITIONS)\nlist(REMOVE_ITEM notes_definitions "_HAS_EXCEPTIONS=0")\nset_target_properties(${BINARY_NAME} PROPERTIES COMPILE_DEFINITIONS "${notes_definitions}")\ntarget_compile_definitions(${BINARY_NAME} PRIVATE _HAS_EXCEPTIONS=1)\nset_source_files_properties(notes_bridge.cpp PROPERTIES COMPILE_OPTIONS "/W4;/WX-")\ntarget_link_libraries(${BINARY_NAME} PRIVATE windowsapp runtimeobject comctl32 shell32 wlanapi dxgi psapi dwmapi)\nadd_custom_command(TARGET ${BINARY_NAME} POST_BUILD\n  COMMAND ${CMAKE_COMMAND} -E copy_directory\n    "${CMAKE_CURRENT_SOURCE_DIR}/resources/notes_icons" "$<TARGET_FILE_DIR:${BINARY_NAME}>/icons")\n'''

def main(s):
    # The generated Flutter entry point already has an HINSTANCE instance
    # parameter. Keep the process-lifetime vault mutex distinctly named.
    marker=re.search(r'(int APIENTRY wWinMain\([\s\S]*?\)\s*\{)',s)
    if marker is None or 'LunaNotesVault_v1' in s:
        raise SystemExit('Unexpected runner entry point')
    pos=marker.end()
    s=s[:pos]+"""
  HANDLE notes_vault_mutex = CreateMutexW(nullptr, TRUE, L"Local\\\\LunaNotesVault_v1");
  if (!notes_vault_mutex || GetLastError() == ERROR_ALREADY_EXISTS) {
    if (notes_vault_mutex) CloseHandle(notes_vault_mutex);
    MessageBoxW(nullptr, L"Notes is already open in this Windows session.", L"Notes", MB_OK | MB_ICONINFORMATION);
    return EXIT_FAILURE;
  }
"""+s[pos:]
    s,n=re.subn(r'window\.Create\(L"notes"', 'window.Create(L"Notes"', s)
    if n!=1: raise SystemExit('Unexpected Windows window title scaffold')
    s=re.sub(r'Win32Window::Size size\(\d+,\s*\d+\);','Win32Window::Size size(1360, 860);',s)
    # The OS closes the mutex handle when this process exits.
    return s

def prepare():
    for filename in ['notes_bridge.h','notes_bridge.cpp']:
        shutil.copyfile(sources/filename,runner/filename)
    shutil.copyfile(sources/'notes_0.ico',runner/'resources'/'app_icon.ico')
    icons=runner/'resources'/'notes_icons'
    icons.mkdir(exist_ok=True)
    for f in sources.glob('notes_*.ico'):
        shutil.copyfile(f,icons/f.name)
    
    update(runner/'flutter_window.h',header)
    update(runner/'flutter_window.cpp',cpp)
    update(runner/'CMakeLists.txt',cmake)
    update(runner/'main.cpp',main)
    rc=runner/'Runner.rc'
    s=rc.read_text(encoding='utf-8')
    # Preserve the template version macros and resource ID; update branding only.
    s=s.replace('"notes"','"Notes"').replace('"notes\\0"','"Notes\\0"')
    s=re.sub(r'(VALUE "CompanyName", )"[^"\n]*"',r'\1"Jared Alasa-as\\0"',s)
    s=re.sub(r'(VALUE "LegalCopyright", )"[^"\n]*"',r'\1"Copyright (c) 2026 Jared Alasa-as and contributors\\0"',s)
    rc.write_text(s,encoding='utf-8')
    print('Notes Windows runner prepared. Native services, original icon and x64 build configuration installed.')

if __name__ == "__main__":
    prepare()
