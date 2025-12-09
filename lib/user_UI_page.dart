import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'calendar.dart';
import 'next_ticket_puller.dart';
import 'group_page.dart';
import 'admin_functions_page.dart';
import 'data_analytics_page.dart';

// --- New Imports & Enums ---
enum _GroupActionState { initial, joining, creating }

// Global function to call Firebase Functions (similar to your pullTickets)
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

// --- UserUIPage Definition ---
class UserUIPage extends StatefulWidget {
  final String userType;
  final String email;

  const UserUIPage({super.key, required this.userType, required this.email});

  @override
  State<UserUIPage> createState() => _UserUIPageState();
}

class _UserUIPageState extends State<UserUIPage> {
  final User? user = FirebaseAuth.instance.currentUser;
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _checkAdminStatus();
  }
  _GroupActionState _groupActionState = _GroupActionState.initial;
  final TextEditingController _groupInputController = TextEditingController();
  bool _isLoading = false;

  // Helper method for navigation
  void _navigateToPage(BuildContext context, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => page),
    );
  }

  // --- Core Group Logic & Admin Check ---
  Future<void> _checkAdminStatus() async {
    if (user == null) return;
    try {
      final adminDoc = await FirebaseFirestore.instance
          .collection('admins')
          .doc(user!.uid)
          .get();

      if (mounted) {
        setState(() {
          _isAdmin = adminDoc.exists;
        });
      }
    } catch (e) {
      print("Error checking admin status: $e");
    }
  }

  Future<void> _handleGroupAction(String functionName, Map<String, dynamic> data) async {
    setState(() {
      _isLoading = true;
    });

    _groupInputController.clear();
    _groupActionState = _GroupActionState.initial;

    try {
      final result = await callGroupFunction(functionName, data);

      String message = result['message'] ?? (functionName == 'createGroup' ? 'Group ${result['groupId']} created!' : 'Group joined successfully!');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.green),
      );

    } on FirebaseFunctionsException catch (e) {
      String errorMessage = e.message ?? "Server error.";
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error: $errorMessage"), backgroundColor: Colors.red),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("An unknown error occurred."), backgroundColor: Colors.red),
      );
    } finally {
      if(mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // --- UI Building Methods ---

  @override
  Widget build(BuildContext context) {
    if (user == null) {
      return const Scaffold(body: Center(child: Text("User not logged in.")));
    }

    // Define TAMU Maroon color
    const Color tamuMaroon = Color(0xFF500000);

    return Scaffold(
      extendBodyBehindAppBar: true, // Allows content to go behind the AppBar
      appBar: AppBar(
        backgroundColor: Colors.transparent, // Transparent AppBar
        elevation: 0, // No shadow
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white), // White icon for contrast
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Top Logo Section
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(top: kToolbarHeight), // Offset for AppBar
            color: tamuMaroon, // Background for the logo
            child: Column(
              children: [
                // Replace 'assets/logo.png' with your actual logo path
                Image.asset(
                  'assets/V3Weathered.png', //
                  height: 80, // Adjust size as needed
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 3),
              ],
            ),
          ),

          // Main Scrollable Content
          Expanded(
            child: CustomScrollView(
              slivers: [
                // 1. User Profile Details Section (Centered)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
                    child: _buildProfileDetails(), // Centered, non-Card version
                  ),
                ),

                // 2. Upcoming Game Section (NextTicketPuller widget directly)
                SliverToBoxAdapter(
                  child: NextTicketPuller(userId: user!.uid),
                ),

                // 3. Group Status and Action Section
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: _buildGroupStatusSection(),
                  ),
                ),

                // 4. Navigation Buttons (at the bottom)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: _buildNavigationButtons(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- Profile Details (New Centered Layout) ---
  Widget _buildProfileDetails() {
    // Determine if a photo URL is available
    final bool hasPhoto = user!.photoURL != null && user!.photoURL!.isNotEmpty;

    // Get the first initial for the fallback display
    final String userInitial = (user!.displayName?.isNotEmpty == true)
        ? user!.displayName![0].toUpperCase()
        : (user!.email?.isNotEmpty == true ? user!.email![0].toUpperCase() : '?');

    // Define a color for the fallback avatar background (e.g., a lighter shade of maroon)
    const Color avatarBackgroundColor = Color(0xFF8D5B5B);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center, // Center horizontally
      children: [
        CircleAvatar(
          radius: 40,
          backgroundColor: hasPhoto ? Colors.grey.shade200 : avatarBackgroundColor,

          // 1. Conditionally use the NetworkImage
          backgroundImage: hasPhoto
              ? NetworkImage(user!.photoURL!)
              : null,

          // 2. Conditionally use the Text widget (initial) or Icon as the child
          child: hasPhoto
              ? null // If photo exists, don't show a child
              : Text(
            userInitial,
            style: const TextStyle(
              fontSize: 32,
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          user!.displayName ?? "User Name",
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Text(
          user!.email ?? "No Email",
          style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  // --- Navigation Buttons Section (Unchanged, but now at the bottom) ---
  Widget _buildNavigationButtons(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Calendar Button
        _buildNavButton(
          context,
          label: 'View Games Schedule',
          icon: Icons.calendar_today,
          page: CalendarPage(userType: widget.userType, email: widget.email),
        ),

        // Admin Buttons (Conditional)
        if (_isAdmin) ...[
          const SizedBox(height: 12.0),
          // Data Analytics Button
          _buildNavButton(
            context,
            label: 'Data Analytics',
            icon: Icons.analytics,
            page: const DataAnalyticsPage(),
            color: Colors.purple,
          ),
          const SizedBox(height: 12.0),
          // Admin Functions Button
          _buildNavButton(
            context,
            label: 'Admin Functions',
            icon: Icons.lock_open,
            page: const AdminFunctionsPage(),
            color: Colors.red,
          ),
        ],
        const SizedBox(height: 20.0), // Extra padding at the very bottom
      ],
    );
  }

  // --- Helper Widget for Buttons (Unchanged) ---
  Widget _buildNavButton(BuildContext context, {required String label, required IconData icon, required Widget page, Color color = Colors.blue}) {
    return ElevatedButton.icon(
      onPressed: () => _navigateToPage(context, page),
      icon: Icon(icon),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: color,
        foregroundColor: Colors.white,
        minimumSize: const Size(double.infinity, 50),
      ),
    );
  }

  // --- Group Status Section (Unchanged) ---
  Widget _buildGroupStatusSection() {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('users').doc(user!.uid).snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || !snapshot.data!.exists) {
          return const SizedBox.shrink();
        }

        final userData = snapshot.data!.data() as Map<String, dynamic>;
        final currentGroupId = userData['currentGroupId'] as String?;

        if (currentGroupId != null) {
          // --- State 1: User IS in a group ---
          return Card(
            elevation: 4,
            color: Colors.lightGreen.shade50,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Text(
                    'You are in group: $currentGroupId',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                      _navigateToPage(
                        context,
                        GroupPage(groupId: currentGroupId),
                      );
                    },
                    icon: const Icon(Icons.people),
                    label: const Text('View My Group'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          );
        } else {
          // --- State 2: User is NOT in a group ---
          return Card(
            elevation: 4,
            color: Colors.blue.shade50,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _buildGroupActionUI(),
            ),
          );
        }
      },
    );
  }

  // --- Group Action UI Logic (Unchanged) ---
  Widget _buildGroupActionUI() {
    switch (_groupActionState) {
      case _GroupActionState.initial:
        return _buildInitialButtons();
      case _GroupActionState.joining:
        return _buildJoinGroupForm();
      case _GroupActionState.creating:
        return _buildCreateGroupForm();
    }
  }

  Widget _buildInitialButtons() {
    return Column(
      children: [
        const Text(
          "Join a group to pull tickets together!",
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            ElevatedButton.icon(
              onPressed: () => _showCreateConfirmation(context),
              icon: const Icon(Icons.add_circle_outline),
              label: const Text("Create Group"),
            ),
            ElevatedButton.icon(
              onPressed: () => setState(() => _groupActionState = _GroupActionState.joining),
              icon: const Icon(Icons.person_add),
              label: const Text("Join Group"),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade600,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // --- Confirmation Dialog for Group Creation (Unchanged) ---
  void _showCreateConfirmation(BuildContext context) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Group Creation'),
        content: const Text('Are you sure you want to create a new group? A unique key will be generated for you.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false), // Cancel
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true), // Create
            child: const Text('CREATE GROUP', style: TextStyle(color: Colors.blue)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      _handleGroupAction('createGroup', {});
    }
  }

  Widget _buildJoinGroupForm() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: () => setState(() {
                _groupActionState = _GroupActionState.initial;
                _groupInputController.clear();
              }),
              icon: const Icon(Icons.arrow_back),
              label: const Text("Back"),
            ),
            const Text("Enter Group Key", style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _groupInputController,
          decoration: const InputDecoration(
            labelText: "Group Key",
            border: OutlineInputBorder(),
          ),
          textCapitalization: TextCapitalization.characters,
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: () {
            if (_groupInputController.text.isNotEmpty) {
              _handleGroupAction('joinGroup', {
                'groupId': _groupInputController.text.toUpperCase(),
                'wantsGuestTicket': false,
              });
            }
          },
          child: const Text("Join"),
        ),
      ],
    );
  }

  Widget _buildCreateGroupForm() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: () => setState(() {
                _groupActionState = _GroupActionState.initial;
                _groupInputController.clear();
              }),
              icon: const Icon(Icons.arrow_back),
              label: const Text("Back"),
            ),
            const Text("Name New Group", style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _groupInputController,
          decoration: const InputDecoration(
            labelText: "New Group Name (e.g., TEAM-AGGIE)",
            border: OutlineInputBorder(),
          ),
          textCapitalization: TextCapitalization.characters,
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: () {
            if (_groupInputController.text.isNotEmpty) {
              _handleGroupAction('createGroup', {
                'groupId': _groupInputController.text.toUpperCase(),
              });
            }
          },
          child: const Text("Create"),
        ),
      ],
    );
  }
}