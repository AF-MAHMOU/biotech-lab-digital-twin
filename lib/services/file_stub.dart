// Stub file for Web platform
// This file is used when dart:io is not available (Web)
// It provides empty stubs to prevent compilation errors

class File {
  final String path;
  File(this.path);
  Future<void> writeAsString(String content) async {}
  Future<void> copy(String destination) async {}
}

class Directory {
  final String path;
  Directory(this.path);
}
