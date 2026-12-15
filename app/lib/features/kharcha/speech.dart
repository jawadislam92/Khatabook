import 'package:flutter/services.dart';

/// The phone's Google speech, through VoiceInput.kt.
const speechChannel = MethodChannel('rozbook/speech');

/// Listens in English until [stopListening] is called, through pauses.
/// Throws a [PlatformException] whose code says why nothing was heard.
Future<String> listenUntilStop() async {
  final result = await speechChannel
      .invokeMethod<Object>('listen', {
        'locale': 'en-US',
        'offline': false,
        'hold': true,
      })
      .timeout(const Duration(minutes: 3));
  if (result is List && result.isNotEmpty) return result.first as String;
  if (result is String) return result;
  throw PlatformException(code: 'empty');
}

Future<void> stopListening() => speechChannel.invokeMethod<void>('stop');
Future<void> cancelListening() => speechChannel.invokeMethod<void>('cancel');
