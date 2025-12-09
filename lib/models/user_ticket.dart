import 'ticket_details.dart';

class UserTicket {
  final String gameId;
  final String gameName; // Assuming you have a way to map ID to a user-friendly name
  final TicketDetails details;

  UserTicket({
    required this.gameId,
    required this.gameName,
    required this.details,
  });
}