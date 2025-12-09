import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

// --- Minimal GameEvent Structure (Define once for the whole project) ---
// Assuming this is the canonical definition for now.
class GameEvent {
  final String id;
  final String name;
  final String sport;
  final DateTime dateTime;

  GameEvent.fromFirestore(this.id, Map<String, dynamic> data)
      : name = data['opponentName'] ?? 'Unknown Game',
        sport = data['sport'] ?? 'Unknown Sport',
        dateTime = (data['gameDate'] as Timestamp).toDate();
}


// --- Global Helper Function (Required for pull functions) ---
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

// --- Individual Ticket Pull Function (Placeholder for pullTicketsSmall) ---
Future<Map<String, dynamic>> pullTicketsSmall({
  required String gameId,
  required bool includeGuest,
  required String deckPreference,
}) async {
  return callGroupFunction('pullTicketsSmall', {
    'gameId': gameId,
    'includeGuest': includeGuest,
    'deckPreference': deckPreference,
  });
}

// --- Group Ticket Pull Function (Placeholder) ---
Future<Map<String, dynamic>> pullTicketsForGroup({
  required String groupId,
  required String deckPreference,
}) async {
  return callGroupFunction('pullTicketsForGroup', {
    'groupId': groupId,
    'deckPreference': deckPreference,
  });
}


// --- NextTicketPuller Widget Definition ---
class NextTicketPuller extends StatefulWidget {
  final String userId;

  const NextTicketPuller({super.key, required this.userId});

  @override
  State<NextTicketPuller> createState() => _NextTicketPullerState();
}

class _NextTicketPullerState extends State<NextTicketPuller> {
  GameEvent? _nextGame;
  bool _isLoadingGame = true;
  bool _isTicketPulled = false;
  String? _currentGroupId;
  String? _groupOwnerUid;
  bool _isLeader = false;
  bool _wantsGroupGuestTicket = false; // New state to hold group guest preference

  // Local state for the pull prompt
  bool _isExpanded = false;
  bool _includeGuest = false;
  String _deckPreference = "1";
  bool _isPulling = false;

  @override
  void initState() {
    super.initState();
    _fetchUserDataAndNextGame();
  }

  // --- Data Fetching ---

  Future<void> _fetchUserDataAndNextGame() async {
    try {
      await _fetchNextGame();

      if (_nextGame == null) {
        if(mounted) setState(() => _isLoadingGame = false);
        return;
      }

      final userDoc = await FirebaseFirestore.instance.collection('users').doc(widget.userId).get();
      final userData = userDoc.data();
      _currentGroupId = userData?['currentGroupId'] as String?;

      // Load user's group guest preference (if they set one)
      _wantsGroupGuestTicket = userData?['wantsGuestTicket'] as bool? ?? false;

      final tickets = userData?['tickets'] as Map<String, dynamic>?;
      _isTicketPulled = tickets != null && tickets.containsKey(_nextGame!.id);

      if (_currentGroupId != null) {
        final groupDoc = await FirebaseFirestore.instance.collection('groups').doc(_currentGroupId).get();
        _groupOwnerUid = groupDoc.data()?['ownerUid'] as String?;
        _isLeader = _groupOwnerUid == widget.userId;
      }

    } catch (e) {
      print("Error during full data fetch: $e");
    }

    if (mounted) {
      setState(() {
        _isLoadingGame = false;
        _isExpanded = false;
        _isPulling = false;
        // Set individual pull preference based on group preference initially
        _includeGuest = _wantsGroupGuestTicket;
      });
    }
  }

  Future<void> _fetchNextGame() async {
    try {
      final now = DateTime.now().toUtc();
      final startOfTodayUtc = DateTime.utc(now.year, now.month, now.day);

      // 1. INDEX-SAFE QUERY: Query ONLY by the 'gameDate' field.
      // This is a simple range query and should not require a composite index.
      final snapshot = await FirebaseFirestore.instance
          .collection("games")
          .where("gameDate", isGreaterThanOrEqualTo: Timestamp.fromDate(startOfTodayUtc))
          .orderBy("gameDate", descending: false)
          .get();

      if (snapshot.docs.isEmpty) {
        _nextGame = null;
        return;
      }

      // 2. CLIENT-SIDE FILTERING: Convert all future games and find the first UNARCHIVED one.
      GameEvent? nextValidGame;

      for (final doc in snapshot.docs) {
        final game = GameEvent.fromFirestore(doc.id, doc.data());
        final gameData = doc.data(); // Access the raw data for the isArchived check

        // 💡 CRITICAL STEP: Check isArchived flag locally in Dart.
        final isArchived = gameData['isArchived'] as bool? ?? true;

        if (!isArchived) {
          // This is the earliest game that is in the future AND not archived.
          nextValidGame = game;
          break;
        }
      }

      _nextGame = nextValidGame;

    } catch (e) {
      print("Error fetching next game: $e");
      _nextGame = null;
    }
  }

  // --- Ticket Pulling Logic ---

  Future<void> _handleTicketPull(BuildContext context, {required bool pullForGroup}) async {
    if (_nextGame == null) return;

    if (pullForGroup && !_isLeader) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("You must be the group leader to pull for the group."), backgroundColor: Colors.red),
      );
      return;
    }
    if (pullForGroup && _currentGroupId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Cannot pull for a group you are not in."), backgroundColor: Colors.red),
      );
      return;
    }

    if (mounted) setState(() => _isPulling = true);

    try {
      if (pullForGroup) {
        await pullTicketsForGroup(
          groupId: _currentGroupId!,
          deckPreference: _deckPreference,
        );
      } else {
        await pullTicketsSmall(
          gameId: _nextGame!.id,
          includeGuest: _includeGuest,
          deckPreference: _deckPreference,
        );
      }

      await _fetchUserDataAndNextGame();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(pullForGroup ? "Group tickets pulled successfully!" : "Ticket pulled successfully!"),
          backgroundColor: Colors.green,
        ),
      );

    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      String errorMessage = e.message ?? "Server error.";
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error: $errorMessage"), backgroundColor: Colors.red),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("An unknown error occurred."), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isPulling = false);
    }
  }

  // --- UI Building ---

  @override
  Widget build(BuildContext context) {
    if (_isLoadingGame) {
      return const Center(child: Padding(
        padding: EdgeInsets.all(16.0),
        child: CircularProgressIndicator(),
      ));
    }

    if (_nextGame == null) {
      return const Center(child: Padding(
        padding: EdgeInsets.all(16.0),
        child: Text("No upcoming games to pull tickets for."),
      ));
    }

    final headerText = _isTicketPulled ? "Ticket Secured ✅" : "Ticket Status: PENDING";
    final headerColor = _isTicketPulled ? Colors.green.shade700 : Colors.orange.shade700;

    final canPull = !_isTicketPulled;

    return Card(
      elevation: 4,
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Column(
        children: [
          // Collapsed Header
          ListTile(
            title: Text(
              _nextGame!.name,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            subtitle: Text(
              DateFormat("EEEE, MMM d @ h:mm a").format(_nextGame!.dateTime),
              style: TextStyle(color: Colors.grey.shade600),
            ),
            trailing: Chip(
              label: Text(headerText),
              backgroundColor: headerColor.withOpacity(0.15),
              labelStyle: TextStyle(color: headerColor, fontWeight: FontWeight.bold),
            ),
            onTap: canPull
                ? () => setState(() => _isExpanded = !_isExpanded)
                : null,
          ),

          // Expanded Pull Form
          if (_isExpanded && canPull)
            _buildPullForm(context),
        ],
      ),
    );
  }

  // In _NextTicketPullerState

  Widget _buildPullForm(BuildContext context) {
    final isGroupLeader = _isLeader;
    final isInGroup = _currentGroupId != null;
    final isPullingState = _isPulling;

    // Determine which guest preference to show/use
    final bool effectiveGuestPreference = isInGroup ? _wantsGroupGuestTicket : _includeGuest;

    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Guest ticket toggle (Adjusted for visual feedback)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text("Include Guest Ticket (Individual Pull)"),
              Switch(
                value: effectiveGuestPreference,
                // Only allow state change if not pulling for the group (or if changing INDIVIDUAL preference)
                onChanged: isInGroup ? null : (val) {
                  // If the user is NOT in a group, this changes the local _includeGuest state
                  setState(() => _includeGuest = val);
                },
              ),
            ],
          ),

          if (isInGroup)
          // Display for users in a group
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Text(
                isGroupLeader
                    ? "Group pull includes guest tickets based on each member's profile setting."
                    : "Your group pull preference is currently set to ${effectiveGuestPreference ? 'INCLUDE' : 'EXCLUDE'} guest ticket. Change this setting in the Group Page.",
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),

          const SizedBox(height: 12),

          // Deck dropdown
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text("Deck Preference"),
              DropdownButton<String>(
                value: _deckPreference,
                items: ["1", "2", "3"]
                    .map((d) => DropdownMenuItem(
                  value: d,
                  child: Text("Deck $d"),
                ))
                    .toList(),
                onChanged: isPullingState ? null : (val) { // Disable dropdown while pulling
                  if (val != null) {
                    setState(() => _deckPreference = val);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 20),

          // --- TICKET PULL BUTTONS ---
          if (isGroupLeader)
          // Leader Buttons: Group Pull and Individual Pull
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Group Pull Button
                ElevatedButton.icon(
                  onPressed: isPullingState ? null : () => _handleTicketPull(context, pullForGroup: true),
                  icon: isPullingState ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.group),
                  label: Text(isPullingState ? 'Pulling Group Tickets...' : "PULL GROUP TICKETS"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
                const SizedBox(height: 12),
                // 2. Individual Pull Button for Leader (for self only)
                ElevatedButton.icon(
                  onPressed: isPullingState ? null : () => _handleTicketPull(context, pullForGroup: false),
                  icon: isPullingState ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.confirmation_num),
                  label: Text(isPullingState ? 'Pulling Individual Ticket...' : "PULL INDIVIDUAL TICKET (Self)"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade500,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ],
            )
          else
          // Non-Leader/Non-Group Member Button: Individual Pull Only
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: isPullingState ? null : () => _handleTicketPull(context, pullForGroup: false),
                icon: isPullingState ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.confirmation_num),
                label: Text(isPullingState ? 'Pulling Ticket...' : "PULL INDIVIDUAL TICKET"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
        ],
      ),
    );
  }
}