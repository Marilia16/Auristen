package app.auristen.auristen

import com.ryanheise.audioservice.AudioServiceActivity

// audio_service needs the shared FlutterEngine provided by AudioServiceActivity
// so background playback and the media notification keep working.
class MainActivity : AudioServiceActivity()
