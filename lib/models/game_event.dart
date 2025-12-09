import 'package:cloud_firestore/cloud_firestore.dart';

class GameEvent {
  final String id;       // Firestore docId
  final String name;     // opponentName
  final String sport;    // sport type
  final DateTime dateTime;

  GameEvent({
    required this.id,
    required this.name,
    required this.sport,
    required this.dateTime,
  });

  factory GameEvent.fromFirestore(String id, Map<String, dynamic> data) {
    return GameEvent(
      id: id,
      name: data["opponentName"] ?? "Unknown Opponent",
      sport: data["sport"] ?? "Unknown Sport",
      dateTime: (data["gameDate"] as Timestamp).toDate(),
    );
  }
}