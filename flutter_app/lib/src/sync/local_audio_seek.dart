/// Finds a chunk and its local offset for a recording-wide seek.
///
/// A target at an interior boundary belongs to the next part. Clamp a seek
/// after the end to the final part's known duration. A zero or negative final
/// duration is unknown, so let the player handle the final offset.
({int index, Duration position})? resolveLocalAudioSeek(
  List<Duration> partDurations,
  Duration requested,
) {
  var remaining = requested.isNegative ? Duration.zero : requested;
  for (var index = 0; index < partDurations.length; index++) {
    final duration = partDurations[index];
    if (index == partDurations.length - 1) {
      final position = duration > Duration.zero && remaining > duration
          ? duration
          : remaining;
      return (index: index, position: position);
    }
    if (duration <= Duration.zero) continue;
    if (remaining < duration) return (index: index, position: remaining);
    remaining -= duration;
  }
  return null;
}
