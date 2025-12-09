import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'firebase_options.dart';
import 'welcome_screen.dart';
import 'student_id_screen.dart';
import 'user_UI_page.dart';
import 'calendar.dart';
import 'next_ticket_puller.dart';

void main() async {
  // 1. MUST be the first line in main()
  WidgetsFlutterBinding.ensureInitialized();

  // 2. MUST be called before any other Firebase service
  try {
    await Firebase.initializeApp();
  } catch (e) {
    // This is a common point of failure (e.g., if google-services.json is bad)
    print("Firebase Initialization Error: $e");
  }

  // 3. Then run the app
  runApp(MyApp());

}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RFID Sports Pass',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  Future<bool> _checkIfUserExists(User user) async {
    final doc = await FirebaseFirestore.instance.collection("users").doc(user.uid).get();
    return doc.exists;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        // Not signed in
        if (!snapshot.hasData) {
          return const WelcomeScreen();
        }

        final user = snapshot.data!;
        return FutureBuilder<bool>(
          future: _checkIfUserExists(user),
          builder: (context, futureSnapshot) {
            if (futureSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            if (futureSnapshot.data == true) {
              // Existing user -> go to the User UI/Home Page
              return UserUIPage( // <-- Use the new widget name
                userType: "student",
                email: user.email ?? "",
              );
            } else {
              // New user → ask for Student ID
              return StudentIdScreen(
                uid: user.uid,
                displayName: user.displayName ?? "",
                email: user.email ?? "",
                photoURL: user.photoURL ?? "",
              );
            }
          },
        );
      },
    );
  }
}

