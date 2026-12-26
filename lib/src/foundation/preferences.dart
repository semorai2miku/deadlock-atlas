/// 本地偏好独立于可重新下载的资源。键和值的格式由使用方定义。
abstract interface class PreferenceStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}
