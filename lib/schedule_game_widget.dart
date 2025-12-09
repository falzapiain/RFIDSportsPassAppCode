// schedule_game_widget.dart

import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:intl/intl.dart';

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

class ScheduleGameWidget extends StatefulWidget {
  const ScheduleGameWidget({super.key});

  @override
  State<ScheduleGameWidget> createState() => _ScheduleGameWidgetState();
}

class _ScheduleGameWidgetState extends State<ScheduleGameWidget> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _gameIdController = TextEditingController();
  final TextEditingController _opponentNameController = TextEditingController();

  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  bool _isHome = true;
  bool _isScheduling = false;

  @override
  void dispose() {
    _gameIdController.dispose();
    _opponentNameController.dispose();
    super.dispose();
  }

  // --- Date Picker Logic ---
  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now(),
      lastDate: DateTime(DateTime.now().year + 5),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  // --- Time Picker Logic ---
  Future<void> _selectTime(BuildContext context) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? const TimeOfDay(hour: 19, minute: 0), // Default to 7:00 PM
    );
    if (picked != null && picked != _selectedTime) {
      setState(() {
        _selectedTime = picked;
      });
    }
  }

  // --- Function Call Logic ---
  Future<void> _scheduleGame() async {
    if (!_formKey.currentState!.validate() || _selectedDate == null || _selectedTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please fill all required fields and select date/time."), backgroundColor: Colors.orange),
      );
      return;
    }

    setState(() { _isScheduling = true; });

    // Format data exactly as the Cloud Function expects
    final String gameDateString = DateFormat('yyyy-MM-dd').format(_selectedDate!); // YYYY-MM-DD
    final String gameTimeString = _selectedTime!.hour.toString().padLeft(2, '0') + ':' + _selectedTime!.minute.toString().padLeft(2, '0'); // HH:MM

    try {
      final result = await callGroupFunction('scheduleNewGame', {
        'gameId': _gameIdController.text.trim(),
        'opponentName': _opponentNameController.text.trim(),
        'gameDate': gameDateString,
        'gameTime': gameTimeString,
        'isHome': _isHome,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['message'] as String? ?? 'Game scheduled successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        // Clear inputs on success
        _gameIdController.clear();
        _opponentNameController.clear();
        setState(() {
          _selectedDate = null;
          _selectedTime = null;
          _isHome = true;
        });
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Scheduling Error: ${e.message}"), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("An unexpected error occurred."), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() { _isScheduling = false; });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Helper text for date/time buttons
    final dateDisplay = _selectedDate == null ? 'Select Date' : DateFormat('EEE, MMM d, yyyy').format(_selectedDate!);
    final timeDisplay = _selectedTime == null ? 'Select Time' : _selectedTime!.format(context);

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- Text Inputs ---
              TextFormField(
                controller: _gameIdController,
                decoration: const InputDecoration(
                  labelText: "Game ID (e.g., 2025_UCLA_BB)",
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value!.trim().isEmpty ? 'Game ID is required.' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _opponentNameController,
                decoration: const InputDecoration(
                  labelText: "Opponent Name (e.g., UCLA Bruins)",
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value!.trim().isEmpty ? 'Opponent Name is required.' : null,
              ),
              const SizedBox(height: 24),

              // --- Date and Time Pickers ---
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _selectDate(context),
                      icon: const Icon(Icons.calendar_today),
                      label: Text(dateDisplay),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _selectTime(context),
                      icon: const Icon(Icons.access_time),
                      label: Text(timeDisplay),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_selectedDate == null || _selectedTime == null)
                const Padding(
                  padding: EdgeInsets.only(left: 8.0, top: 4),
                  child: Text('Date and Time must be selected.', style: TextStyle(color: Colors.red, fontSize: 12)),
                ),
              const SizedBox(height: 24),

              // --- Is Home Checkbox ---
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text("Is this a Home Game?", style: TextStyle(fontSize: 16)),
                  Checkbox(
                    value: _isHome,
                    onChanged: (val) {
                      if (val != null) setState(() => _isHome = val);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 32),

              // --- Schedule Button ---
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isScheduling ? null : _scheduleGame,
                  icon: _isScheduling
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.event_available),
                  label: Text(_isScheduling ? 'Scheduling Game...' : "SCHEDULE NEW GAME"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.indigo,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}