// Stub file for mobile platforms
// This file provides empty stubs for HTML APIs that are only available on Web

class Blob {
  Blob(List<dynamic> data, [String? type]);
  // Stub implementation - methods won't be called on mobile since code is in kIsWeb blocks
}

class Url {
  static String createObjectUrlFromBlob(Blob blob) => '';
  static void revokeObjectUrl(String url) {}
}

class AnchorElement {
  AnchorElement({String? href});
  void setAttribute(String name, String value) {}
  void click() {}
}
