import 'dart:io';

/// Jumlah core logis perangkat (di browser: `null`).
int? processorCount() => Platform.numberOfProcessors;
