import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:community_charts_flutter/community_charts_flutter.dart' as charts;
import 'package:cloud_functions/cloud_functions.dart';
import 'dart:convert';

// Define TAMU Colors for consistency
const Color tamuMaroon = Color(0xFF500000);
const Color tamuGray = Color(0xFFEDBFBF);
const Color tamuGreen = Color(0xFF007A33);

// --- Data Models (Unchanged) ---
class GameEvent {
  final String id;
  final String name;
  final DateTime dateTime;
  final int totalCapacity;

  GameEvent.fromFirestore(this.id, Map<String, dynamic> data)
      : name = data['opponentName'] ?? 'Unknown Game',
        dateTime = (data['gameDate'] as Timestamp).toDate(),
        totalCapacity = data['studentCapacity'] as int? ?? 29700;

  @override
  String toString() => name;
}

class HistoricalGameData {
  final String gameId;
  final String opponentName;
  final DateTime gameDate;
  final int guestTicketsIssued;
  final int studentTicketsIssued;
  final int totalActivations;
  final int totalTicketsIssued;

  HistoricalGameData.fromJson(Map<String, dynamic> data)
      : gameId = data['gameId'] as String? ?? 'N/A',
        opponentName = data['opponentName'] as String? ?? 'Unknown',
        gameDate = DateTime.tryParse(data['gameDate'] as String? ?? '') ??
            DateTime(2000),

  // 💡 FIX: Robustly cast numeric values to int
        guestTicketsIssued = (data['guestTicketsIssued'] as num? ?? 0).toInt(),
        studentTicketsIssued = (data['studentTicketsIssued'] as num? ?? 0)
            .toInt(),
        totalActivations = (data['totalActivations'] as num? ?? 0).toInt(),
        totalTicketsIssued = (data['totalTicketsIssued'] as num? ?? 0).toInt();
}

class TicketData {
  final String category;
  final int count;
  final charts.Color color;

  TicketData(this.category, this.count, Color flutterColor)
      : color = charts.Color(
      r: flutterColor.red,
      g: flutterColor.green,
      b: flutterColor.blue,
      a: flutterColor.alpha);
}

// --- The Most Aggressive Type Conversion ---
// --- The Most Aggressive Type Conversion ---
Future<List<HistoricalGameData>> fetchHistoricalGameStats({int limit = 10}) async {
  try {
    final HttpsCallable callable = FirebaseFunctions.instance.httpsCallable(
      'getTicketCountsAcrossGames',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
    );

    final HttpsCallableResult result = await callable.call({'limit': limit});

    // 💡 FINAL FIX: Serialize and Deserialize to destroy the internal _Map type.
    if (result.data == null) {
      return [];
    }

    // 1. Convert the internal map structure to a standard JSON string.
    final String jsonString = jsonEncode(result.data);

    // 2. Decode the JSON string back into a standard Dart Map<String, dynamic>.
    // This process bypasses the persistent 'type _Map<Object?, Object?>' error.
    final Map<String, dynamic> data = jsonDecode(jsonString) as Map<String, dynamic>;

    // 3. Extract the 'games' list (using safe checking)
    final List<dynamic> gamesJson = data['games'] is List ? data['games'] as List<dynamic> : [];

    if (gamesJson.isEmpty) {
      return [];
    }

    // 4. Process the list into your model objects
    return gamesJson
        .map((json) => HistoricalGameData.fromJson(json as Map<String, dynamic>))
        .toList();

  } on FirebaseFunctionsException catch (e) {
    print("Cloud Function Error: ${e.message}");
    throw Exception("Failed to fetch historical data: ${e.message}");
  } catch (e) {
    print("Client Error: $e");
    throw Exception('Failed to fetch historical game stats due to a client-side error: $e');
  }
}

// --- DataAnalyticsPage (Unchanged) ---
class DataAnalyticsPage extends StatefulWidget {
  const DataAnalyticsPage({super.key});

  @override
  State<DataAnalyticsPage> createState() => _DataAnalyticsPageState();
}

class _DataAnalyticsPageState extends State<DataAnalyticsPage> {
  List<GameEvent> _upcomingGames = [];
  GameEvent? _selectedGame;
  bool _isLoadingGames = true;
  int _currentPage = 0;
  final PageController _pageController = PageController();

  @override
  void initState() {
    super.initState();
    _fetchUpcomingGames();
  }

  Future<void> _fetchUpcomingGames() async {
    try {
      final now = DateTime.now();
      final startOfToday = DateTime(now.year, now.month, now.day);

      final snapshot = await FirebaseFirestore.instance
          .collection("games")
          .where("gameDate", isGreaterThanOrEqualTo: Timestamp.fromDate(startOfToday))
          .orderBy("gameDate", descending: false)
          .get();

      final games = snapshot.docs
          .map((doc) => GameEvent.fromFirestore(doc.id, doc.data()))
          .toList();

      if (mounted) {
        setState(() {
          _upcomingGames = games;
          if (games.isNotEmpty) {
            _selectedGame = games.first;
          }
          _isLoadingGames = false;
        });
      }
    } catch (e) {
      print("Error fetching upcoming games for analytics: $e");
      if (mounted) {
        setState(() => _isLoadingGames = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_currentPage == 0 ? 'Live Ticket Status' : 'Historical Analytics'),
        backgroundColor: tamuMaroon,
        foregroundColor: Colors.white,
      ),
      body: _isLoadingGames
          ? const Center(child: CircularProgressIndicator())
          : Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_currentPage == 0)
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: _buildGameSelector(),
            ),

          Expanded(
            child: PageView(
              controller: _pageController,
              onPageChanged: (index) {
                setState(() {
                  _currentPage = index;
                });
              },
              children: [
                _buildLiveStatusPage(),
                const HistoricalBarChart(),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.only(bottom: 16.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                    Icons.circle,
                    size: 10,
                    color: _currentPage == 0 ? tamuMaroon : Colors.grey.shade300
                ),
                const SizedBox(width: 8),
                Icon(
                    Icons.circle,
                    size: 10,
                    color: _currentPage == 1 ? tamuMaroon : Colors.grey.shade300
                ),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildLiveStatusPage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Text(
            "Live Ticket Status",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        Expanded(
          child: _selectedGame == null
              ? const Center(child: Text("No upcoming games to analyze."))
              : TicketStatusChart(
            gameId: _selectedGame!.id,
            totalCapacity: _selectedGame!.totalCapacity,
          ),
        ),
      ],
    );
  }

  Widget _buildGameSelector() {
    if (_upcomingGames.isEmpty) {
      return const Text("No upcoming games found.", style: TextStyle(color: Colors.grey));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("Analyze Game:", style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8.0),
        DropdownButton<GameEvent>(
          value: _selectedGame,
          isExpanded: true,
          hint: const Text("Select a Game"),
          items: _upcomingGames.map((game) {
            return DropdownMenuItem<GameEvent>(
              value: game,
              child: Text("${game.name} (${game.dateTime.month}/${game.dateTime.day})"),
            );
          }).toList(),
          onChanged: (GameEvent? newGame) {
            if (newGame != null) {
              setState(() {
                _selectedGame = newGame;
              });
            }
          },
        ),
      ],
    );
  }
}

// --- Pie Chart Widget (Unchanged) ---
class TicketStatusChart extends StatelessWidget {
  final String gameId;
  final int totalCapacity;

  const TicketStatusChart({
    super.key,
    required this.gameId,
    required this.totalCapacity,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('games').doc(gameId).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError || !snapshot.hasData || !snapshot.data!.exists || snapshot.data!.data() == null) {
          return const Center(child: Text("Game data not found."));
        }

        final gameData = snapshot.data!.data() as Map<String, dynamic>;
        final int maxCapacity = totalCapacity;
        final stats = gameData['stats'] as Map<String, dynamic>?;
        final int reservedTickets = stats?['totalTicketsIssued'] as int? ?? 0;
        final int availableTickets = maxCapacity - reservedTickets;
        final int finalAvailable = availableTickets > 0 ? availableTickets : 0;

        if (maxCapacity <= 0) {
          return const Center(child: Text("Total ticket capacity is zero."));
        }

        final List<TicketData> data = [
          TicketData(
              'Reserved (${(reservedTickets / maxCapacity * 100).toStringAsFixed(1)}%)',
              reservedTickets,
              tamuMaroon
          ),
          TicketData(
              'Available (${(finalAvailable / maxCapacity * 100).toStringAsFixed(1)}%)',
              finalAvailable,
              tamuGray
          ),
        ];

        final series = [
          charts.Series<TicketData, String>(
            id: 'Ticket Status',
            domainFn: (TicketData data, _) => data.category,
            measureFn: (TicketData data, _) => data.count,
            colorFn: (TicketData data, _) => data.color,
            data: data,
            labelAccessorFn: (TicketData data, _) => "${data.category}\n${data.count}",
          )
        ];

        return Padding(
          padding: const EdgeInsets.all(8.0),
          child: charts.PieChart<String>(
            series,
            animate: true,
            defaultRenderer: charts.ArcRendererConfig<String>(
                arcRendererDecorators: [
                  charts.ArcLabelDecorator<String>(
                      labelPosition: charts.ArcLabelPosition.auto,
                      outsideLabelStyleSpec: charts.TextStyleSpec(
                        fontSize: 12,
                        color: charts.MaterialPalette.black,
                      )
                  )
                ]
            ),
            behaviors: [
              charts.DatumLegend(
                position: charts.BehaviorPosition.bottom,
                horizontalFirst: false,
                cellPadding: const EdgeInsets.only(right: 4.0, bottom: 4.0),
                entryTextStyle: charts.TextStyleSpec(
                  color: charts.MaterialPalette.black,
                  fontSize: 14,
                ),
              )
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------
// --- Historical Bar Chart Widget (FIXED) ---
// ---------------------------------------------
class HistoricalBarChart extends StatelessWidget {
  const HistoricalBarChart({super.key});

  // Helper function to create the legend below the title
  Widget _buildColorLegend() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          // Student Tickets Legend
          Container(
            width: 12,
            height: 12,
            color: tamuMaroon, // tamuMaroon (Student Tickets)
          ),
          const SizedBox(width: 6),
          const Text('Student Tickets', style: TextStyle(fontSize: 12)),
          const SizedBox(width: 20),

          // Guest Tickets Legend
          Container(
            width: 12,
            height: 12,
            color: Colors.blue.shade400, // Colors.blue.shade400 (Guest Tickets)
          ),
          const SizedBox(width: 6),
          const Text('Guest Tickets', style: TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<HistoricalGameData>>(
      future: fetchHistoricalGameStats(limit: 10),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text("Error: ${snapshot.error}"));
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(child: Text("No historical data available."));
        }

        final historicalData = snapshot.data!;

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Text(
                  "Tickets Issued by Type (Stacked)",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),

              // ➡️ NEW LEGEND ADDED HERE
              _buildColorLegend(),

              _buildChart(historicalData),
              const Padding(
                padding: EdgeInsets.only(left: 16.0, top: 16.0, bottom: 8.0),
                child: Text(
                  "Game Details",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              _buildGameList(historicalData),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  // Define _buildChart as a private method of HistoricalBarChart
  Widget _buildChart(List<HistoricalGameData> historicalData) {
    final List<charts.Series<HistoricalGameData, String>> seriesList = [
      charts.Series<HistoricalGameData, String>(
        id: 'Guest Tickets Issued',
        domainFn: (data, _) => data.opponentName,
        measureFn: (data, _) => data.guestTicketsIssued,
        colorFn: (_, __) => charts.ColorUtil.fromDartColor(Colors.blue.shade400),
        data: historicalData,
        displayName: 'Guest Tickets',
      ),
      charts.Series<HistoricalGameData, String>(
        id: 'Student Tickets Issued',
        domainFn: (data, _) => data.opponentName,
        measureFn: (data, _) => data.studentTicketsIssued,
        colorFn: (_, __) => charts.ColorUtil.fromDartColor(tamuMaroon),
        data: historicalData,
        displayName: 'Student Tickets',
      ),
    ];

    return SizedBox(
      height: 300,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0),
        child: charts.BarChart(
          seriesList,
          animate: true,
            // Ensure the charts. prefix is correctly seen for the enum
          barGroupingType: charts.BarGroupingType.stacked,
          domainAxis: const charts.AxisSpec<String>(
            renderSpec: charts.SmallTickRendererSpec(
              labelRotation: 45,
              labelStyle: charts.TextStyleSpec(fontSize: 12),
            ),
          ),
          // Your previous fix was correct for the type argument issue
          primaryMeasureAxis: const charts.NumericAxisSpec(
            tickProviderSpec: charts.BasicNumericTickProviderSpec(
              desiredTickCount: 5,
            ),
          ),
          // ... behaviors (unchanged) ...
        ),
      ),
    );
  }

  // Define _buildGameList as a private method of HistoricalBarChart
  Widget _buildGameList(List<HistoricalGameData> historicalData) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: historicalData.length,
      itemBuilder: (context, index) {
        final data = historicalData[index];
        final total = data.totalTicketsIssued;
        final guest = data.guestTicketsIssued;
        final student = data.studentTicketsIssued;

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.opponentName,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text(
                  'Date: ${data.gameDate.month}/${data.gameDate.day}/${data.gameDate.year}',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total Issued:', style: TextStyle(fontWeight: FontWeight.w500)),
                    Text('$total', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Student Tickets:', style: TextStyle(color: tamuMaroon)),
                    Text('$student'),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Guest Tickets:', style: TextStyle(color: Colors.blue.shade400)),
                    Text('$guest'),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Activations (Attendance):'),
                    Text('${data.totalActivations}'),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}