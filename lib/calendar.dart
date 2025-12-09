import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:table_calendar/table_calendar.dart'; // ⭐ NEW IMPORT ⭐
import '../models/game_event.dart';

// Remove all Firebase Functions imports and the global pullTickets function

// --- CalendarPage Definition ---
class CalendarPage extends StatefulWidget {
  final String userType;
  final String email;
  final String? currentGroupId;

  const CalendarPage({
    super.key,
    required this.userType,
    required this.email,
    this.currentGroupId,
  });

  @override
  _CalendarPageState createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  List<GameEvent> games = [];
  bool _isLoading = true;
  String? _groupOwnerUid;

  // ⭐ Calendar State Variables ⭐
  CalendarFormat _calendarFormat = CalendarFormat.month;
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();

  // List of games for the currently selected day
  List<GameEvent> _selectedDayGames = [];

  @override
  void initState() {
    super.initState();
    loadGamesFromFirestore().then((_) {
      // Initialize the list of games for the starting date
      _onDaySelected(_selectedDay, _focusedDay);
    });
    // Removed _loadGroupOwner() as ticket pulling is now gone from this page.
  }

  // --- Date Logic ---

  bool isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  // Called when the user taps a day on the calendar
  void _onDaySelected(DateTime selectedDay, DateTime focusedDay) {
    if (!isSameDay(_selectedDay, selectedDay)) {
      setState(() {
        _selectedDay = selectedDay;
        _focusedDay = focusedDay;

        // Filter the main game list for the selected day
        _selectedDayGames = games.where((game) {
          return isSameDay(game.dateTime, selectedDay);
        }).toList();

        // Sort games by time
        _selectedDayGames.sort((a, b) => a.dateTime.compareTo(b.dateTime));
      });
    }
  }

  // --- Data Loading ---

  Future<void> loadGamesFromFirestore() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection("games")
          .orderBy("gameDate")
          .get();

      if (mounted) {
        setState(() {
          games = snapshot.docs
              .map((doc) => GameEvent.fromFirestore(doc.id, doc.data()))
              .toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      print("Error loading games from Firestore: $e");
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // --- UI Building ---

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Game Schedule"),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ⭐ 1. THE CALENDAR VIEW ⭐
          TableCalendar(
            firstDay: DateTime.utc(2023, 1, 1),
            lastDay: DateTime.utc(2026, 12, 31),
            focusedDay: _focusedDay,
            calendarFormat: _calendarFormat,
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),

            // Handle day selection
            onDaySelected: _onDaySelected,

            // Handle month change (updates _focusedDay for internal state)
            onPageChanged: (focusedDay) {
              _focusedDay = focusedDay;
            },

            // Hide/Show 2-week/Week view button
            onFormatChanged: (format) {
              if (_calendarFormat != format) {
                setState(() {
                  _calendarFormat = format;
                });
              }
            },

            // Appearance and Styling
            calendarStyle: CalendarStyle(
              todayDecoration: BoxDecoration(
                color: Colors.blue.shade100,
                shape: BoxShape.circle,
              ),
              selectedDecoration: const BoxDecoration(
                color: Colors.blue,
                shape: BoxShape.circle,
              ),
            ),
            headerStyle: const HeaderStyle(
              formatButtonVisible: false,
              titleCentered: true,
            ),

            // Optionally mark days with games (shows a dot)
            eventLoader: (day) {
              return games.where((game) => isSameDay(game.dateTime, day)).toList();
            },
          ),

          // ⭐ 2. Separator and Header ⭐
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              'Games on ${DateFormat.yMMMEd().format(_selectedDay)}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),

          // ⭐ 3. Game List for Selected Day ⭐
          Expanded(
            child: _selectedDayGames.isEmpty
                ? Center(child: Text("No games scheduled for ${DateFormat.MMMEd().format(_selectedDay)}."))
                : ListView.builder(
              itemCount: _selectedDayGames.length,
              itemBuilder: (context, index) {
                final game = _selectedDayGames[index];
                final formattedTime = DateFormat("h:mm a").format(game.dateTime);

                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 4,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _showGameDetails(context, game), // Re-use details function
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            game.name,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            "Time: $formattedTime | Sport: ${game.sport}",
                            style: TextStyle(fontSize: 16, color: Colors.grey[700]),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // --- Game Details Modal (Stripped of ticket functions) ---

  void _showGameDetails(BuildContext context, GameEvent game) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.4,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(20.0),
          child: ListView(
            controller: scrollController,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                game.name,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text("Sport: ${game.sport}", style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 4),
              Text("Date: ${DateFormat.yMMMMd().format(game.dateTime)}",
                  style: const TextStyle(fontSize: 16)),
              Text("Time: ${DateFormat.jm().format(game.dateTime)}",
                  style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 20),
              const Text(
                "Check the My Tickets or Group Pull section to reserve your tickets.",
                style: TextStyle(color: Colors.blueGrey),
                textAlign: TextAlign.center,
              )
            ],
          ),
        ),
      ),
    );
  }
}