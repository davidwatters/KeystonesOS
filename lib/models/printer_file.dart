class PrinterFile {
  const PrinterFile({
    required this.path,
    required this.name,
    this.size = 0,
    this.modified = 0,
    this.thumbnailPath,
    this.estimatedTime = 0,
    this.filamentTotal = 0,
  });

  final String path;
  final String name;
  final int size;
  final double modified;
  final String? thumbnailPath;
  final double estimatedTime;
  final double filamentTotal;
}
