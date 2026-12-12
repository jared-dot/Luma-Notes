#!/usr/bin/env python3
"""Source contract checks, not a native compiler or device test."""
from pathlib import Path
import struct
import runpy
import re
root=Path(__file__).resolve().parents[1]
def content(name):return (root/name).read_text(encoding='utf-8')
def require(test,label):
    if not test:raise SystemExit('FAIL '+label)
    print('PASS '+label)
main=content('lib/main.dart');editor=content('lib/editor.dart');board=content('lib/board.dart')
bridge=content('tool/windows/notes_bridge.cpp');runner=content('tool/prepare_windows.py');wf=content('.github/workflows/build-windows.yml')
require('WindowsPlatform.install()' in main and 'WindowsPlatform.vaultDirectory()' in main,'Windows startup and vault route')
require(all('saveNotesFile(' in x and 'FilePicker.platform.saveFile(' not in x for x in [main,editor,board]),'Desktop export writes selected destination')
require(all('WindowsPlatform.drops.listen' in x for x in [main,editor,board]),'Explorer drops routed in library and editors')
require(all('"'+name+'"' in bridge for name in ['luna/pdf','luna/audio','luna/clipboard','luna/network','luna/icon','luna/windows-pen','luna/window']),'Native service registrations')
require('Windows.Data.Pdf' in bridge and 'MediaPlayer' in bridge and 'GetPointerPenInfoHistory' in bridge,'Native PDF, media, and pen history implementations')
require('if(Platform.isWindows)return await _pickWindows' in content('lib/native_pdf.dart'),'PDF import Windows path')
require('LunaFloatingPane' in main and 'TweenAnimationBuilder<Size?>' in main and 'LunaAnimatedSidebar' in editor and 'popupMotion.reverse()' in content('lib/shared_pen_toolbar.dart'),'Shared sidebar and reversible popup motion')
require('com.luna.notes' in content('tool/prepare_android.py') and 'NOTES_SIGNING_BUNDLE' in content('.github/workflows/build-android.yml'),'Android app identity and signing workflow')
require('windows-2022' in wf and 'flutter build windows --release' in wf and 'flutter test' in wf and 'vcruntime140.dll' in wf,'Windows release build and runtime packaging')
for index in range(10):
    ico=(root/f'tool/windows/notes_{index}.ico').read_bytes()
    reserved,kind,count=struct.unpack_from('<HHH',ico)
    if reserved!=0 or kind!=1 or count<1:raise SystemExit('Invalid icon')
    for i in range(count):
        size,offset=struct.unpack_from('<II',ico,6+16*i+8)
        if size<=0 or offset+size>len(ico):raise SystemExit('Invalid icon frame')
print('PASS 10 original-style Windows icon resources')
require('notes_bridge.cpp' in runner and 'windowsapp' in runner and 'LunaNotesVault_v1' in runner,'Runner bridge linking and single-instance guard')
# Exercise the generator with the real conflicting parameter name from CI.
# Importing the transform must not change any runner files.
patch_main=runpy.run_path(str(root/'tool/prepare_windows.py'))['main']
fixture = """int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t* command_line, _In_ int show_command) {
  // Attach to console when present (e.g.,'flutter run') or create a
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"notes", origin, size)) return EXIT_FAILURE;
  return EXIT_SUCCESS;
}
"""
patched=patch_main(fixture)
require('HINSTANCE instance' in patched and not re.search(r'\bHANDLE\s+instance\b',patched)
        and patched.count('CreateMutexW(')==1
        and 'HANDLE notes_vault_mutex = CreateMutexW(' in patched
        and 'CloseHandle(notes_vault_mutex)' in patched
        and 'L"Local\\\\LunaNotesVault_v1"' in patched
        and 'window.Create(L"Notes"' in patched
        and 'Win32Window::Size size(1360, 860)' in patched,
        'Runner entry point preserves HINSTANCE and uses distinct vault mutex')
actual=root/'windows/runner/main.cpp'
if actual.exists():
    generated=actual.read_text(encoding='utf-8')
    require('HANDLE notes_vault_mutex = CreateMutexW(' in generated
            and not re.search(r'\bHANDLE\s+instance\b', generated)
            and generated.count('CreateMutexW(')==1,
            'Generated Windows entry point has no mutex parameter collision')
print('Windows source audit passed; Windows compiler, Flutter tests and hardware verification remain required.')
