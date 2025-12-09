import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'calendar.dart';
import 'student_id_screen.dart';
import 'user_UI_page.dart'; // Ensure this is imported for navigation later

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  Future<void> _signInWithGoogle(BuildContext context) async {
    try {
      final googleSignIn = GoogleSignIn(
        clientId: "727443759788-vpjcddofmr48ij532q594u95db03kfiu.apps.googleusercontent.com",
        scopes: ['email'],
      );

      // 🛑 FIX: Sign out first to prompt user for account selection
      await googleSignIn.signOut();

      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) return;

      final googleAuth = await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final userCred = await FirebaseAuth.instance.signInWithCredential(credential);
      final user = userCred.user;
      if (user == null) return;

      // Check if user exists in Firestore
      final doc = FirebaseFirestore.instance.collection('users').doc(user.uid);
      final snapshot = await doc.get();

      // Navigate based on whether the user is new or existing
      if (!snapshot.exists) {
        // New user → go to StudentIdScreen
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => StudentIdScreen(
              uid: user.uid,
              displayName: user.displayName ?? "",
              email: user.email ?? "",
              photoURL: user.photoURL ?? "",
            ),
          ),
        );
      } else {
        // Existing user → go straight to UserUIPage (or CalendarPage if AuthGate handles it)
        // Since AuthGate handles navigation after login, we can simply rely on that,
        // but for a clean sign-in flow, we'll navigate directly to the intended home.
        final data = snapshot.data()!;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => UserUIPage(
              userType: "student", // assuming student for now
              email: data["email"],
            ),
          ),
        );
      }
    } catch (e) {
      print("Google Sign-In failed: $e");
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Login failed: ${e.toString()}")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF500000), Color(0xFF7F0000)], // Texas A&M scheme
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SingleChildScrollView( // ⬅️ FIX: Added to prevent overflow
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: MediaQuery.of(context).size.height, // Ensure it fills the screen height
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(height: MediaQuery.of(context).padding.top + 20), // Top padding
                  Image.asset(
                    'assets/V3Weathered.png', // keep your logo here
                    height: 120,
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    "Welcome to Texas A&M SportsPass",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26, // Increased size for better visual
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 80), // Increased spacing
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      minimumSize: const Size(double.infinity, 50), // Full width button
                    ),
                    onPressed: () => _signInWithGoogle(context),
                    icon: Image.asset(
                      'assets/google_logo.png',
                      height: 24,
                    ),
                    label: const Text(
                      "Sign in with Google",
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 40),
                  SizedBox(height: MediaQuery.of(context).padding.bottom + 20), // Bottom padding
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}