import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  FirebaseAuth? _auth;
  bool _googleInitialized = false;

  User? get currentUser => _auth?.currentUser;
  bool get isAvailable => _auth != null;

  Future<void> init(FirebaseApp? app, {String? serverClientId}) async {
    if (app == null) {
      _auth = null;
      return;
    }
    _auth = FirebaseAuth.instanceFor(app: app);
    if (!_googleInitialized) {
      await GoogleSignIn.instance.initialize(serverClientId: serverClientId);
      _googleInitialized = true;
    }
  }

  Future<User?> signInWithGoogle() async {
    if (_auth == null) return null;
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) return null;

    final credential = GoogleAuthProvider.credential(idToken: idToken);
    final result = await _auth!.signInWithCredential(credential);
    return result.user;
  }

  Future<void> signOut() async {
    await GoogleSignIn.instance.signOut();
    await _auth?.signOut();
  }
}
