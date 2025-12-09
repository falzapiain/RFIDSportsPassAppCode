// bot_ticket_reservation_widget.dart

import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'dart:math';

// --- Global function to call Firebase Functions (Must be available) ---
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

class BotTicketReservationsWidget extends StatefulWidget {
  final String deckPreference;
  final bool includeGuest;

  const BotTicketReservationsWidget({
    super.key,
    required this.deckPreference,
    required this.includeGuest,
  });

  @override
  State<BotTicketReservationsWidget> createState() => _BotTicketReservationsWidgetState();
}

class _BotTicketReservationsWidgetState extends State<BotTicketReservationsWidget> {
  int _totalBotCount = 0;
  List<String> _allBotUids = []; // List of all BOT UIDs (e.g., BOT001, BOT002...)
  List<String> _eligibleBotUids = []; // List of UIDs *without* tickets for the next game

  bool _isLoading = true;
  bool _isProcessingBots = false;

  // State for Admin Input
  final TextEditingController _botsToReserveController = TextEditingController();
  int _botsToReserve = 0;
  int _processedBots = 0;

  // Hardcoded for simulation: A Cloud Function *should* exist to list all bot UIDs.
  final int _maxBotsInSystem = 100; // Simulated total bot count

  @override
  void initState() {
    super.initState();
    _fetchAndFilterBots();
    _botsToReserveController.text = '0';
    _botsToReserveController.addListener(_updateBotsToReserve);
  }

  @override
  void dispose() {
    _botsToReserveController.removeListener(_updateBotsToReserve);
    _botsToReserveController.dispose();
    super.dispose();
  }

  // Update state when the text field changes
  void _updateBotsToReserve() {
    final int? value = int.tryParse(_botsToReserveController.text);
    setState(() {
      if (value != null) {
        // Enforce maximum limit based on eligibility
        _botsToReserve = min(value, _eligibleBotUids.length);
        if (value > _eligibleBotUids.length) {
          // Optionally clamp the text field value back to max
          _botsToReserveController.text = _eligibleBotUids.length.toString();
        }
      } else {
        _botsToReserve = 0;
      }
    });
  }

  // Step 1: Fetch total count and simulate filtering to find eligible UIDs
  Future<void> _fetchAndFilterBots() async {
    setState(() { _isLoading = true; });
    try {
      // 1. Get Total Bot Count (from Cloud Function)
      final countResult = await callGroupFunction('getBotCount', {});
      _totalBotCount = countResult['botCount'] as int? ?? 0;

      // --- SIMULATION START ---
      // 2. Simulate fetching all UIDs (In a real app, this should be a CF)
      _allBotUids = List<String>.generate(
          _totalBotCount > 0 ? _totalBotCount : _maxBotsInSystem,
              (i) => "BOT${(i + 1).toString().padLeft(3, '0')}"
      );

      // 3. Simulate filtering (Actual eligibility check is done inside adminReserveTicketsForBots,
      // but we need a better client-side estimate for the UI. For now, we simulate that
      // a percentage are already reserved, or you need a custom CF to filter UIDs efficiently.)

      // To demonstrate the logic, we'll simulate that 20% of the bots are already reserved.
      final int reservedCount = (_allBotUids.length * 0.2).toInt();
      _eligibleBotUids = _allBotUids.sublist(reservedCount); // Skip the first 20%
      // --- SIMULATION END ---

      if (mounted) {
        setState(() {
          _isLoading = false;
          _botsToReserveController.text = _eligibleBotUids.length.toString();
          _botsToReserve = _eligibleBotUids.length;
        });
      }
    } on FirebaseFunctionsException catch (e) {
      print("Error fetching bot data: ${e.message}");
      if (mounted) {
        setState(() { _isLoading = false; });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error fetching bot data: ${e.message}"), backgroundColor: Colors.red),
        );
      }
    }
  }

  // Step 2: Orchestrate the bulk reservation process
  Future<void> _reserveTicketsInChunks() async {
    if (_isProcessingBots || _botsToReserve <= 0) return;

    setState(() {
      _isProcessingBots = true;
      _processedBots = 0;
    });

    // The list of UIDs to process is a slice of the eligible list
    final uidsToProcess = _eligibleBotUids.take(_botsToReserve).toList();
    final totalToProcess = uidsToProcess.length;

    int? nextStartIndex = 0; // We start at index 0 of the *selected* list
    List<dynamic> allResults = [];
    const maxPerCall = 20; // Matches Cloud Function default

    try {
      while (nextStartIndex != null && nextStartIndex < totalToProcess && mounted) {

        // Pass the full UIDs list to the CF, but use startIndex/maxPerCall to slice it internally
        final result = await callGroupFunction('adminReserveTicketsForBots', {
          'botUids': uidsToProcess,
          'includeGuest': widget.includeGuest,
          'deckPreference': widget.deckPreference,
          'startIndex': nextStartIndex, // Index into the `uidsToProcess` array
          'maxPerCall': maxPerCall,
        });

        // The CF returns the index *within the passed botUids array*
        nextStartIndex = result['nextStartIndex'] as int?;
        final currentProcessed = result['processed'] as int? ?? 0;
        final currentResults = result['results'] as List<dynamic>? ?? [];
        allResults.addAll(currentResults);

        setState(() {
          _processedBots += currentProcessed;
        });

        await Future.delayed(const Duration(milliseconds: 300));
      }

      // Final success message and cleanup
      if (mounted) {
        final successful = allResults.where((r) => r['status'] == 'ok').length;
        final failed = allResults.length - successful;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Batch Reserve Complete! Success: $successful, Failed: $failed"),
            backgroundColor: successful > 0 ? Colors.green : Colors.orange,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Bulk Reservation Error: ${e.message}"), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("An unknown client error occurred."), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingBots = false;
          // Re-fetch to update eligibility status after processing
          _fetchAndFilterBots();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    // Determine the maximum number of bots that can be pulled
    final int maxBotsAvailable = _eligibleBotUids.length;
    final int botsCurrentlySelected = _botsToReserve;
    final int totalBotsInSystem = _totalBotCount;

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- Summary Stats ---
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Total Bot Accounts:", style: TextStyle(fontSize: 16)),
                Text("$totalBotsInSystem", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.blue)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Bots Eligible (No Ticket):", style: TextStyle(fontSize: 16)),
                Text("$maxBotsAvailable", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: maxBotsAvailable > 0 ? Colors.green.shade700 : Colors.red)),
              ],
            ),
            const SizedBox(height: 20),

            // --- Reservation Inputs ---
            Text(
              "Tickets per Bot: ${widget.includeGuest ? 2 : 1}, Preferred Deck: Deck ${widget.deckPreference}",
              style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _botsToReserveController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: "Number of Bots to Reserve Tickets for",
                hintText: "Enter a number up to $maxBotsAvailable",
                border: const OutlineInputBorder(),
                errorText: botsCurrentlySelected > maxBotsAvailable
                    ? 'Cannot exceed $maxBotsAvailable eligible bots.'
                    : null,
                suffixText: 'Max: $maxBotsAvailable',
              ),
            ),
            const SizedBox(height: 20),

            // --- Bulk Reservation Button ---
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isProcessingBots || botsCurrentlySelected <= 0 || botsCurrentlySelected > maxBotsAvailable
                    ? null
                    : _reserveTicketsInChunks,
                icon: _isProcessingBots
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.flash_on),
                label: Text(_isProcessingBots
                    ? 'Processing $_processedBots/$botsCurrentlySelected Bots...'
                    : "START BULK BOT RESERVATION ($botsCurrentlySelected)"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigo,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),

            // --- Progress Indicator ---
            if (_isProcessingBots) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: _processedBots / botsCurrentlySelected,
                minHeight: 8,
                backgroundColor: Colors.indigo.shade100,
                color: Colors.indigo.shade600,
              ),
              const SizedBox(height: 8),
              Center(child: Text("Total tickets: ${botsCurrentlySelected * (widget.includeGuest ? 2 : 1)}")),
            ],
          ],
        ),
      ),
    );
  }
}