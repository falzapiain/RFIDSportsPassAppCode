// admin_functions_page.dart

import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'bot_ticket_reservation_widget.dart';
import 'schedule_game_widget.dart';

// Assuming callGroupFunction is available or copied here from the main context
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

class AdminFunctionsPage extends StatefulWidget {
  const AdminFunctionsPage({super.key});

  @override
  State<AdminFunctionsPage> createState() => _AdminFunctionsPageState();
}

class _AdminFunctionsPageState extends State<AdminFunctionsPage> {
  final TextEditingController _uidController = TextEditingController();
  String _deckPreference = '1';
  bool _includeGuest = false;
  bool _isLoading = false;

  Future<void> _adminPullTicket() async {
    if (_uidController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Target UID cannot be empty."), backgroundColor: Colors.orange),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final result = await callGroupFunction('adminPullTicketForUser', {
        'targetUid': _uidController.text.trim(),
        'includeGuest': _includeGuest,
        'deckPreference': _deckPreference,
      });

      if (mounted) {
        final assignedTickets = result['tickets'] as List<dynamic>;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Success! Pulled ${assignedTickets.length} ticket(s) for ${result['targetUid']}"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: ${e.message ?? "Server error."}"), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("An unknown error occurred."), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Functions')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Single-User Ticket Pull Widget
            _buildSingleUserPullSection(context),

            const SizedBox(height: 40),

            // 2. Bulk Bot Ticket Reservation Widget
            const Text(
              'Bulk Bot Ticket Reservations',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const Divider(),
            const SizedBox(height: 16),
            BotTicketReservationsWidget(
              deckPreference: _deckPreference,
              includeGuest: _includeGuest,
            ),

            const SizedBox(height: 40), // <--- New Separator

            // 3. Game Scheduling Widget <--- NEW SECTION
            const Text(
              'Schedule New Game',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const Divider(),
            const SizedBox(height: 16),
            const ScheduleGameWidget(), // <--- The new widget
          ],
        ),
      ),
    );
  }

  Widget _buildSingleUserPullSection(BuildContext context) {
    // This function contains all the UI and controls for the single-user pull
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Pull Ticket for Single User',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const Divider(),
        const SizedBox(height: 16),

        // Target UID Input
        TextField(
          controller: _uidController,
          decoration: const InputDecoration(
            labelText: "Target User UID",
            border: OutlineInputBorder(),
            hintText: "Enter the user's Firebase UID",
          ),
        ),
        const SizedBox(height: 24),

        // Include Guest Switch (Controls state for both widgets)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text("Include Guest Ticket", style: TextStyle(fontSize: 16)),
            Switch(
              value: _includeGuest,
              onChanged: (val) => setState(() => _includeGuest = val), // Updates shared state
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Deck Preference Dropdown (Controls state for both widgets)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text("Deck Preference", style: TextStyle(fontSize: 16)),
            DropdownButton<String>(
              value: _deckPreference,
              items: ["1", "2", "3"]
                  .map((d) => DropdownMenuItem(
                value: d,
                child: Text("Deck $d"),
              ))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _deckPreference = val); // Updates shared state
              },
            ),
          ],
        ),
        const SizedBox(height: 32),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _isLoading ? null : _adminPullTicket,
            icon: _isLoading
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.verified_user),
            label: Text(_isLoading ? 'Pulling Ticket...' : "ADMIN PULL TICKET"),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
      ],
    );
  }
}