import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

class AdminPage extends StatefulWidget {
  final String email;

  const AdminPage({super.key, required this.email});

  @override
  _AdminPageState createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  List<dynamic> games = [];

  @override
  void initState() {
    super.initState();
    loadGames();
  }

  Future<void> loadGames() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final localPath = '${dir.path}/games.json';
      final file = File(localPath);

      if (!(await file.exists())) {
        final contents = await rootBundle.loadString('assets/games.json');
        await file.writeAsString(contents);
      }

      final jsonStr = await file.readAsString();
      final List<dynamic> jsonData = jsonDecode(jsonStr);

      setState(() {
        games = jsonData;
        games.sort((a, b) =>
            DateTime.parse(a['dateTime']).compareTo(DateTime.parse(b['dateTime'])));
      });
    } catch (e) {
      print('Failed to load games: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Administrator Dashboard'),
      ),
      body: games.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
        itemCount: games.length,
        itemBuilder: (context, index) {
          final game = games[index];
          final dateTime = DateTime.parse(game['dateTime']);
          final formattedDate =
          DateFormat("EEEE, MMM d • h:mm a").format(dateTime);

          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
            elevation: 4,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    game['name'],
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(formattedDate),
                  const SizedBox(height: 4),
                  Text('Stadium: ${game['stadium'] ?? "Unknown"}'),
                  const SizedBox(height: 4),
                  Text('Seats left: ${game['seats']}'),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
