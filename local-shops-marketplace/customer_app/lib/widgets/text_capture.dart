import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../core/design.dart';
import '../core/providers.dart';
import '../core/spoken_list.dart';
import '../services/list_ocr.dart';
import 'common.dart';
import 'input_bar.dart';

/// Fills [controller] from a photo, speech or typing.
class TextCapture extends ConsumerStatefulWidget {
  const TextCapture({
    required this.controller,
    required this.label,
    required this.hint,
    this.startWith,
    this.onDone,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String hint;

  /// `photo`, `voice` or `type` to begin at once, when the customer has already
  /// chosen on the page before.
  final String? startWith;

  /// Called when speaking or a photo has filled in the text.
  final VoidCallback? onDone;

  @override
  ConsumerState<TextCapture> createState() => _TextCaptureState();
}

class _TextCaptureState extends ConsumerState<TextCapture> {
  final _picker = ImagePicker();
  final _speech = SpeechToText();
  final _typing = FocusNode();
  Uint8List? _photoBytes;
  bool _isReadingPhoto = false;

  /// True from the first tap until the customer stops, even while the speech
  /// engine takes a break.
  bool _isListening = false;
  late bool _speakHindi = ref.read(preferencesProvider).useHindi;
  SpokenList _spoken = SpokenList();
  String _typedBefore = '';
  String _localeId = 'hi-IN';
  Timer? _pauseTimer;
  Timer? _silenceTimer;
  Timer? _restartTimer;

  /// A gap this long starts a new item.
  static const _pause = Duration(milliseconds: 900);
  static const _longSilence = Duration(seconds: 12);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      switch (widget.startWith) {
        case 'photo':
          _choosePhoto();
        case 'voice':
          _start();
        case 'type':
          _typing.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _typing.dispose();
    _stopTimers();
    if (_isListening) unawaited(_speech.cancel());
    super.dispose();
  }

  Future<void> _choosePhoto() async {
    final tr = ref.trNow;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (icon, label, source) in [
              (
                Icons.camera_alt_outlined,
                tr('Take photo', 'फ़ोटो लें'),
                ImageSource.camera,
              ),
              (
                Icons.photo_library_outlined,
                tr('Choose photo', 'फ़ोटो चुनें'),
                ImageSource.gallery,
              ),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(context, source),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source != null && mounted) await _pickPhoto(source);
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final tr = ref.trNow;
    try {
      final image = await _picker.pickImage(
        source: source,
        imageQuality: 88,
        maxWidth: 1800,
      );
      if (image == null || !mounted) return;
      setState(() {
        _isReadingPhoto = true;
        _photoBytes = null;
      });
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() => _photoBytes = bytes);
      final text = (await recognizeListText(image)).trim();
      if (!mounted) return;
      if (text.isEmpty) {
        showMessage(
          context,
          tr(
            'No text found. You can type the items below.',
            'लिखा हुआ सामान नहीं मिला। नीचे खुद लिखें।',
          ),
        );
      } else {
        // Keep anything already typed or read from an earlier photo.
        widget.controller.text = [
          if (widget.controller.text.trim().isNotEmpty)
            widget.controller.text.trim(),
          text,
        ].join('\n');
        widget.onDone?.call();
      }
    } on UnsupportedError {
      if (mounted) {
        showMessage(
          context,
          tr(
            'Photo reading works in the Android and iPhone app.',
            'फ़ोटो पढ़ने की सुविधा Android और iPhone ऐप में है।',
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        showMessage(
          context,
          tr(
            'We could not read this photo. Try another photo or type the items.',
            'फ़ोटो पढ़ नहीं पाए। दूसरी फ़ोटो चुनें या सामान लिखें।',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isReadingPhoto = false);
    }
  }

  void _stopTimers() {
    _pauseTimer?.cancel();
    _silenceTimer?.cancel();
    _restartTimer?.cancel();
  }

  void _waitForWords() {
    _silenceTimer?.cancel();
    _silenceTimer = Timer(_longSilence, _finish);
  }

  void _showSpoken() {
    final text = [
      if (_typedBefore.isNotEmpty) _typedBefore,
      ..._spoken.lines,
    ].join('\n');
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _onStatus(String status) {
    if (!mounted || !_isListening || status == SpeechToText.listeningStatus) {
      return;
    }
    // Phones stop after a short silence. Go on until the customer is done.
    // A phone may still send its last words before it says "done".
    final hasAllWords = kIsWeb || status == SpeechToText.doneStatus;
    _restartIn(Duration(milliseconds: hasAllWords ? 200 : 2000));
  }

  void _restartIn(Duration delay) {
    _restartTimer?.cancel();
    _restartTimer = Timer(delay, () async {
      if (!mounted || !_isListening) return;
      _spoken.endSession();
      try {
        await _listen();
      } catch (_) {
        // The engine was still busy. The silence timer ends this.
        _restartIn(const Duration(milliseconds: 500));
      }
    });
  }

  void _onError(SpeechRecognitionError error) {
    // Silence and unclear words are normal while someone thinks.
    const normal = {
      'error_no_match',
      'error_speech_timeout',
      'error_busy',
      'error_client',
      'no-speech',
      'aborted',
    };
    if (!mounted || !_isListening || normal.contains(error.errorMsg)) return;
    _showVoiceError(
      ref.trNow(
        'The microphone stopped. Allow the microphone and check the internet.',
        'माइक बंद हो गया। माइक की अनुमति और इंटरनेट जाँचें।',
      ),
    );
  }

  void _showVoiceError(String message) {
    _stopTimers();
    setState(() => _isListening = false);
    showMessage(context, message);
  }

  Future<void> _listen() => _speech.listen(
    onResult: (result) {
      if (!mounted) return;
      final before = _spoken.lines.join(' ');
      _spoken.hear(result.recognizedWords);
      if (_spoken.lines.join(' ') == before) return;
      _showSpoken();
      if (!_isListening) return;
      _waitForWords();
      _pauseTimer?.cancel();
      _pauseTimer = Timer(_pause, _spoken.pause);
    },
    listenOptions: SpeechListenOptions(
      localeId: _localeId,
      partialResults: true,
      cancelOnError: false,
      listenMode: ListenMode.dictation,
    ),
  );

  Future<void> _start() async {
    final tr = ref.trNow;
    setState(() => _isListening = true);
    try {
      final isReady = await _speech.initialize();
      if (!mounted) return;
      if (!isReady) {
        _showVoiceError(
          tr(
            'Speaking is not available here. Allow the microphone, or type.',
            'यहाँ बोलने की सुविधा नहीं है। माइक की अनुमति दें या लिखें।',
          ),
        );
        return;
      }
      // The engine is shared and would keep the listeners of an older page.
      _speech
        ..statusListener = _onStatus
        ..errorListener = _onError;
      final language = _speakHindi ? 'hi' : 'en';
      final locales = [
        for (final locale in await _speech.locales()) locale.localeId,
      ];
      if (!mounted || !_isListening) return;
      String plain(String id) => id.toLowerCase().replaceAll('_', '-');
      _localeId =
          locales.where((id) => plain(id) == '$language-in').firstOrNull ??
          locales.where((id) => plain(id).startsWith(language)).firstOrNull ??
          '$language-IN';
      _typedBefore = widget.controller.text.trim();
      _spoken = SpokenList();
      _waitForWords();
      await _listen();
    } catch (error) {
      if (mounted) {
        _showVoiceError(
          tr(
            'Listening did not start. Please try again.',
            'सुनना शुरू नहीं हुआ। फिर कोशिश करें।',
          ),
        );
      }
    }
  }

  Future<void> _finish() async {
    if (!_isListening) return;
    _stopTimers();
    setState(() => _isListening = false);
    await _speech.stop();
    // The last words can arrive just after stopping.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (mounted && _spoken.lines.isNotEmpty) widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final colors = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall;
    final photo = _photoBytes;
    final isFree = !_isListening && !_isReadingPhoto;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: widget.controller,
              focusNode: _typing,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: widget.label,
                hintText: widget.hint,
                hintMaxLines: 3,
                alignLabelWithHint: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.fromLTRB(6, 12, 6, 12),
              ),
            ),
            if (photo != null || _isReadingPhoto)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    if (photo != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          photo,
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                        ),
                      ),
                    if (_isReadingPhoto) ...[
                      const SizedBox(width: 12),
                      const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr('Reading your photo…', 'फ़ोटो पढ़ रहे हैं…'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            InputBar(
              ways: [
                InputWay(
                  icon: Icons.photo_camera_rounded,
                  label: tr('Photo', 'फ़ोटो'),
                  color: InputWay.photoColor,
                  onTap: isFree ? _choosePhoto : null,
                ),
                _isListening
                    ? InputWay(
                        icon: Icons.stop_rounded,
                        label: tr('Done', 'पूरा हुआ'),
                        color: Brand.red,
                        onTap: _finish,
                      )
                    : InputWay(
                        icon: Icons.mic_rounded,
                        label: tr('Speak', 'बोलें'),
                        color: InputWay.speakColor,
                        onTap: isFree ? _start : null,
                      ),
                InputWay(
                  icon: Icons.keyboard_rounded,
                  label: tr('Type', 'लिखें'),
                  color: InputWay.typeColor,
                  onTap: isFree ? _typing.requestFocus : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isListening
                        ? tr(
                            'Listening… say an item, stop for a moment, then say the next.',
                            'सुन रहे हैं… एक सामान बोलें, थोड़ा रुकें, फिर अगला बोलें।',
                          )
                        : tr('Language for speaking', 'बोलने की भाषा'),
                    style: _isListening
                        ? small?.copyWith(color: colors.error)
                        : small,
                  ),
                ),
                if (!_isListening)
                  for (final (label, isHindi) in const [
                    ('हिन्दी', true),
                    ('English', false),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: ChoiceChip(
                        label: Text(label),
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        selected: _speakHindi == isHindi,
                        onSelected: (_) =>
                            setState(() => _speakHindi = isHindi),
                      ),
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
