import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_database/firebase_database.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../data/models/chat_message_model.dart';
import '../../../data/models/user_model.dart';
import '../../../data/sources/organization_source.dart';

class OrganizationChatTab extends StatefulWidget {
  final String organizationId;

  const OrganizationChatTab({super.key, required this.organizationId});

  @override
  State<OrganizationChatTab> createState() => _OrganizationChatTabState();
}

class _OrganizationChatTabState extends State<OrganizationChatTab> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  final OrganizationSource _orgSource = OrganizationSource();
  Map<String, UserModel> _userCache = {};

  Stream<DatabaseEvent> get _messagesStream => _database
      .child('organizations/${widget.organizationId}/chat')
      .orderByChild('timestamp')
      .limitToLast(100)
      .onValue;

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleMessagesUpdate(List<ChatMessage> messages) {
    // Auto-scroll to bottom
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final messageText = _messageController.text.trim();
    if (messageText.isEmpty) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.user;
    if (user == null) return;

    try {
      final messageRef = _database.child('organizations/${widget.organizationId}/chat').push();
      final now = DateTime.now();

      final message = ChatMessage(
        id: messageRef.key!,
        organizationId: widget.organizationId,
        userId: user.uid,
        userName: user.displayName.isNotEmpty ? user.displayName : user.email.split('@')[0],
        message: messageText,
        timestamp: now,
        userEmail: user.email,
      );

      await messageRef.set(message.toMap());
      _messageController.clear();

      // Auto-scroll will be handled by StreamBuilder update
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error sending message: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<UserModel?> _getUserProfile(String userId) async {
    if (_userCache.containsKey(userId)) {
      return _userCache[userId];
    }

    final user = await _orgSource.getUserProfile(userId);
    if (user != null) {
      _userCache[userId] = user;
    }
    return user;
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUserId = authProvider.user?.uid;

    return Column(
      children: [
        // Messages List
        Expanded(
          child: StreamBuilder<DatabaseEvent>(
            stream: _messagesStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              List<ChatMessage> messages = [];
              
              if (snapshot.hasData && snapshot.data!.snapshot.exists) {
                final data = Map<String, dynamic>.from(
                  snapshot.data!.snapshot.value as Map
                );

                data.forEach((key, value) {
                  final messageData = Map<String, dynamic>.from(value as Map);
                  messages.add(ChatMessage.fromMap(messageData, key));
                });

                // Sort by timestamp
                messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
                
                // Trigger scroll after messages are loaded
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _handleMessagesUpdate(messages);
                });
              }

              if (messages.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.chat_bubble_outline,
                        size: 64,
                        color: context.themeTextSecondary.withOpacity(0.5),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No messages yet',
                        style: TextStyle(
                          fontSize: 16,
                          color: context.themeTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Start the conversation!',
                        style: TextStyle(
                          fontSize: 14,
                          color: context.themeTextSecondary.withOpacity(0.7),
                        ),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final message = messages[index];
                  final isCurrentUser = message.userId == currentUserId;

                  return _buildMessageBubble(message, isCurrentUser);
                },
              );
            },
          ),
        ),

        // Message Input
        Container(
          decoration: BoxDecoration(
            color: context.themeSurface,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 4,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          padding: const EdgeInsets.all(16),
          child: SafeArea(
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    decoration: InputDecoration(
                      hintText: 'Type a message...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(color: context.themeBorder),
                      ),
                      filled: true,
                      fillColor: context.themeCardBackground,
                      hintStyle: TextStyle(color: context.themeTextHint),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white),
                    onPressed: _sendMessage,
                    tooltip: 'Send',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMessageBubble(ChatMessage message, bool isCurrentUser) {
    // Handle system messages
    if (message.isSystem) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: context.themeCardBackground.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: context.themeBorder.withOpacity(0.3),
                    width: 1,
                  ),
                ),
                child: Text(
                  message.message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.themeTextSecondary,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment:
            isCurrentUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isCurrentUser) ...[
            FutureBuilder<UserModel?>(
              future: _getUserProfile(message.userId),
              builder: (context, snapshot) {
                final user = snapshot.data;
                final displayName = user?.displayName.isNotEmpty == true
                    ? user!.displayName
                    : message.userName;
                final initial = displayName.isNotEmpty
                    ? displayName[0].toUpperCase()
                    : message.userEmail?[0].toUpperCase() ?? '?';

                return CircleAvatar(
                  radius: 16,
                  backgroundColor: AppColors.primary.withOpacity(0.1),
                  child: Text(
                    initial,
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: isCurrentUser
                    ? AppColors.primary
                    : context.themeCardBackground,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isCurrentUser)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: FutureBuilder<UserModel?>(
                        future: _getUserProfile(message.userId),
                        builder: (context, snapshot) {
                          final user = snapshot.data;
                          final displayName = user?.displayName.isNotEmpty == true
                              ? user!.displayName
                              : message.userName;

                          return Text(
                            displayName,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isCurrentUser
                                  ? Colors.white.withOpacity(0.9)
                                  : context.themeTextPrimary,
                            ),
                          );
                        },
                      ),
                    ),
                  Text(
                    message.message,
                    style: TextStyle(
                      fontSize: 14,
                      color: isCurrentUser ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatTime(message.timestamp),
                    style: TextStyle(
                      fontSize: 10,
                      color: isCurrentUser
                          ? Colors.white.withOpacity(0.7)
                          : context.themeTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isCurrentUser) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.primary.withOpacity(0.1),
              child: Text(
                (Provider.of<AuthProvider>(context, listen: false)
                            .user
                            ?.displayName
                            .isNotEmpty ==
                        true
                    ? Provider.of<AuthProvider>(context, listen: false)
                        .user!
                        .displayName[0]
                    : Provider.of<AuthProvider>(context, listen: false)
                            .user
                            ?.email[0] ??
                        '?').toUpperCase(),
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatTime(DateTime timestamp) {
    final now = DateTime.now();
    final diff = now.difference(timestamp);

    if (diff.inDays == 0) {
      // Today - show time
      final hour = timestamp.hour;
      final minute = timestamp.minute.toString().padLeft(2, '0');
      final period = hour >= 12 ? 'PM' : 'AM';
      final displayHour = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
      return '$displayHour:$minute $period';
    } else if (diff.inDays == 1) {
      return 'Yesterday';
    } else if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    } else {
      return '${timestamp.day}/${timestamp.month}/${timestamp.year}';
    }
  }
}

