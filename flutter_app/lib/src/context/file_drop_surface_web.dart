import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'dropped_file.dart';
import 'file_drop_surface.dart';

FileDropSurface createFileDropSurface() => _BrowserFileDropSurface();

/// Drops anywhere on the document, not on one widget.
///
/// The listeners live on `document` so the whole page accepts a file, which is
/// what makes the gesture worth having: the owner drops onto the window they
/// are already looking at instead of aiming at a target. While no listener is
/// attached the browser keeps its own behavior, which is to open the file and
/// navigate away from the app.
class _BrowserFileDropSurface implements FileDropSurface {
  void Function(bool hovering)? _onHover;
  void Function(List<DroppedFile> files)? _onDrop;
  void Function(Object error)? _onError;

  JSFunction? _enterListener;
  JSFunction? _overListener;
  JSFunction? _leaveListener;
  JSFunction? _dropListener;

  /// How many nested elements the pointer is currently inside. `dragleave`
  /// fires when a drag crosses into a child element, so a plain boolean would
  /// flicker the overlay off while the file is still over the page.
  int _depth = 0;

  @override
  bool get isAvailable => true;

  @override
  void start({
    required void Function(bool hovering) onHover,
    required void Function(List<DroppedFile> files) onDrop,
    required void Function(Object error) onError,
  }) {
    stop();
    _onHover = onHover;
    _onDrop = onDrop;
    _onError = onError;
    final doc = web.document;
    _enterListener = ((web.DragEvent e) => _enter(e)).toJS;
    _overListener = ((web.DragEvent e) => _over(e)).toJS;
    _leaveListener = ((web.DragEvent e) => _leave(e)).toJS;
    _dropListener = ((web.DragEvent e) => unawaited(_drop(e))).toJS;
    doc.addEventListener('dragenter', _enterListener);
    doc.addEventListener('dragover', _overListener);
    doc.addEventListener('dragleave', _leaveListener);
    doc.addEventListener('drop', _dropListener);
  }

  @override
  void stop() {
    final doc = web.document;
    if (_enterListener != null) {
      doc.removeEventListener('dragenter', _enterListener);
      _enterListener = null;
    }
    if (_overListener != null) {
      doc.removeEventListener('dragover', _overListener);
      _overListener = null;
    }
    if (_leaveListener != null) {
      doc.removeEventListener('dragleave', _leaveListener);
      _leaveListener = null;
    }
    if (_dropListener != null) {
      doc.removeEventListener('drop', _dropListener);
      _dropListener = null;
    }
    if (_depth != 0) {
      _depth = 0;
      _onHover?.call(false);
    }
    _onHover = null;
    _onDrop = null;
    _onError = null;
  }

  /// Whether the drag carries files. Dragging selected text or a link inside
  /// the app must keep behaving as it always has.
  bool _carriesFiles(web.DragEvent event) {
    final types = event.dataTransfer?.types.toDart;
    if (types == null) return false;
    return types.any((t) => t.toDart == 'Files');
  }

  void _enter(web.DragEvent event) {
    if (!_carriesFiles(event)) return;
    event.preventDefault();
    _depth += 1;
    if (_depth == 1) _onHover?.call(true);
  }

  void _over(web.DragEvent event) {
    if (!_carriesFiles(event)) return;
    // Without cancelling the default the browser refuses the drop outright and
    // the `drop` event never arrives.
    event.preventDefault();
    event.dataTransfer?.dropEffect = 'copy';
  }

  void _leave(web.DragEvent event) {
    if (!_carriesFiles(event)) return;
    event.preventDefault();
    _depth = _depth > 0 ? _depth - 1 : 0;
    if (_depth == 0) _onHover?.call(false);
  }

  Future<void> _drop(web.DragEvent event) async {
    if (!_carriesFiles(event)) return;
    event.preventDefault();
    _depth = 0;
    _onHover?.call(false);
    final fileList = event.dataTransfer?.files;
    if (fileList == null || fileList.length == 0) return;
    final void Function(List<DroppedFile>)? deliver = _onDrop;
    final void Function(Object)? report = _onError;
    final List<DroppedFile> read = <DroppedFile>[];
    for (var i = 0; i < fileList.length; i++) {
      final file = fileList.item(i);
      if (file == null) continue;
      try {
        read.add(
          DroppedFile(
            name: file.name,
            bytes: await _read(file),
            declaredType: file.type,
          ),
        );
      } catch (error) {
        // A folder, or a file the browser cannot open, fails here. The rest of
        // the drop is still worth keeping.
        report?.call(error);
      }
    }
    if (read.isNotEmpty) deliver?.call(read);
  }

  Future<Uint8List> _read(web.File file) async {
    try {
      final buffer = await file.arrayBuffer().toDart;
      return buffer.toDart.asUint8List();
    } catch (_) {
      throw _unreadable(file);
    }
  }

  Exception _unreadable(web.File file) =>
      FileDropReadException(file.name.isEmpty ? 'file' : file.name);
}
