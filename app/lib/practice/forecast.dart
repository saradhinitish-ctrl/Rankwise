import 'package:flutter/foundation.dart';

/// A small weather mark on Today (round 2, mood weather). Holds an index only; null shows nothing. Saved in the
/// Practice settings as 'forecast' so it is there before the private area is opened.
final studyForecast = ValueNotifier<int?>(null);
