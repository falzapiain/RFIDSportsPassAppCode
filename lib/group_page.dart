import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart'; // <-- REQUIRED IMPORT

// Helper function to call your Firebase Functions (since it's not in this file)
Future<Map<String, dynamic>> callGroupFunction(String functionName, Map<String, dynamic> data) async {
  try {
    final HttpsCallable callable = FirebaseFunctions.instance.httpsCallable(functionName);
    final HttpsCallableResult result = await callable.call(data);
    return result.data as Map<String, dynamic>;
  } on FirebaseFunctionsException catch (e) {
    throw e;
  } catch (e) {
    throw Exception('Function call failed due to network or unknown client-side error: $e');
  }
}


class GroupPage extends StatelessWidget {
  final String groupId;

  const GroupPage({super.key, required this.groupId});

  // --- Leave Group Logic ---
  void _handleLeaveGroup(BuildContext context) async {
    // 1. Show confirmation dialog
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Leave Group'),
        content: Text('Are you sure you want to leave the group "$groupId"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false), // Cancel
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true), // Leave
            child: const Text('LEAVE GROUP', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    // 2. Execute Firebase Function
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Leaving group...')),
    );

    try {
      await callGroupFunction('leaveGroup', {}); // No data needed, UID is in auth context

      // 3. Success: Show message and pop back to the UserUI page
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Successfully left the group.'), backgroundColor: Colors.green),
        );
        Navigator.of(context).pop(); // Go back to UserUIPage
      }
    } on FirebaseFunctionsException catch (e) {
      // 4. Failure: Display error
      if (context.mounted) {
        String errorMessage = e.message ?? "Server error.";
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error leaving group: $errorMessage"), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("An unknown error occurred."), backgroundColor: Colors.red),
        );
      }
    }
  }

  // --- Helper to extract member data from the Firestore Group map ---
  List<Map<String, dynamic>> _parseMembers(Map<String, dynamic>? membersMap, String ownerUid) {
    if (membersMap == null || membersMap.isEmpty) return [];

    List<Map<String, dynamic>> membersList = [];

    membersMap.forEach((uid, data) {
      if (data is Map<String, dynamic>) {
        // Create a temporary map to hold member data and add the role
        Map<String, dynamic> memberData = Map.from(data);

        // Add UID and Role (Leader/Member)
        memberData['uid'] = uid;
        memberData['isLeader'] = uid == ownerUid;

        membersList.add(memberData);
      }
    });

    // Sort so the leader is always at the top
    membersList.sort((a, b) => b['isLeader'] ? 1 : (a['isLeader'] ? -1 : 0));

    return membersList;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Group: $groupId'),
        backgroundColor: Colors.indigo,
        // LEAVE GROUP BUTTON
        actions: [
          TextButton(
            onPressed: () => _handleLeaveGroup(context),
            child: const Text(
              'Leave Group',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection('groups').doc(groupId).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error loading group: ${snapshot.error}'));
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            // After leaving the group, the user document will refresh first,
            // then the GroupPage will disappear when popped.
            // If the user navigates back here manually, this handles the error.
            return const Center(child: Text('Group not found or disbanded.'));
          }

          final groupData = snapshot.data!.data() as Map<String, dynamic>;
          final membersMap = groupData['members'] as Map<String, dynamic>?;
          final ownerUid = groupData['ownerUid'] as String?;

          if (ownerUid == null) {
            return const Center(child: Text('Group data is incomplete (missing owner).'));
          }

          final members = _parseMembers(membersMap, ownerUid);

          // 2. Display the Member List
          return ListView.builder(
            itemCount: members.length + 1, // +1 for the header
            itemBuilder: (context, index) {
              if (index == 0) {
                return _buildGroupHeader(context, members.length);
              }

              final member = members[index - 1];
              final isLeader = member['isLeader'] as bool;
              final wantsGuest = member['wantsGuestTicket'] as bool? ?? false;
              final photoURL = member['photoURL'] as String?;
              final displayName = member['displayName'] as String? ?? 'Unknown Member';
              final isCurrentUser = member['uid'] == FirebaseAuth.instance.currentUser?.uid;

              return Card(
                elevation: 2,
                margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundImage: photoURL != null ? NetworkImage(photoURL) : null,
                    child: photoURL == null ? const Icon(Icons.person) : null,
                  ),
                  title: Text(
                    displayName + (isCurrentUser ? ' (You)' : ''),
                    style: TextStyle(fontWeight: isLeader ? FontWeight.bold : FontWeight.normal),
                  ),
                  subtitle: Text(
                    'Ticket(s) requested: ${wantsGuest ? 'Student + Guest' : 'Student only'}',
                    style: TextStyle(color: wantsGuest ? Colors.green.shade700 : Colors.grey.shade600),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: isLeader ? Colors.amber.shade100 : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      isLeader ? 'LEADER' : 'MEMBER',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: isLeader ? Colors.amber.shade800 : Colors.black54,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  // Custom header widget
  Widget _buildGroupHeader(BuildContext context, int count) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Text(
        'Current Members ($count)',
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.indigo.shade800,
        ),
      ),
    );
  }
}