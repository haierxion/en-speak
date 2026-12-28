import 'core.dart';
import 'services/asr.dart';
import 'services/tts_audio.dart';

late AppState gState;
final TtsSpeaker gTts = TtsSpeaker();
final RecorderService gRec = RecorderService();
final WhisperService gWhisper = WhisperService();
