typedef SpeechPlaybackSettings = ({double speed, double pitch});

/// Applies the same finite preference bounds in Settings and the driver.
class SpeechPreferences {
  static const speedDefault = 0.5;
  static const pitchDefault = 1.0;
  static const minimumSpeed = 0.1;
  static const maximumSpeed = 1.0;
  static const minimumPitch = 0.5;
  static const maximumPitch = 2.0;

  static double speed(String? value) =>
      _value(value, speedDefault, minimumSpeed, maximumSpeed);

  static double pitch(String? value) =>
      _value(value, pitchDefault, minimumPitch, maximumPitch);

  static double _value(
    String? stored,
    double fallback,
    double min,
    double max,
  ) {
    final value = double.tryParse(stored ?? '');
    return value != null && value.isFinite ? value.clamp(min, max) : fallback;
  }
}
