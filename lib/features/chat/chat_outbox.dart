import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Account/conversation scoped retry IDs survive navigation and app restarts.
/// Stores message drafts only; never stores Auth tokens or passwords.
class ChatOutbox {
  ChatOutbox(this.userId, this.conversationId);
  final String userId, conversationId;
  String get key => 'chat-outbox:$userId:$conversationId';
  Future<Map<String, String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return {};
    return Map<String, String>.from(jsonDecode(raw) as Map);
  }

  Future<void> save(Map<String, String> drafts) async {
    final prefs = await SharedPreferences.getInstance();
    final ok = drafts.isEmpty
        ? await prefs.remove(key)
        : await prefs.setString(key, jsonEncode(drafts));
    if (!ok) throw StateError('Could not persist retry state');
  }
}
