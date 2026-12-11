#ifndef RUNNER_NOTES_BRIDGE_H_
#define RUNNER_NOTES_BRIDGE_H_
#include <windows.h>
#include <flutter/binary_messenger.h>
#include <flutter/flutter_view.h>
#include <memory>
#include <optional>
class NotesBridge {
 public:
  NotesBridge(flutter::BinaryMessenger* messenger, HWND window, HWND view, flutter::FlutterView* flutter_view);
  ~NotesBridge();
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);
 private:
  struct State;
  std::unique_ptr<State> state_;
};
#endif
