import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

Future<void>? _init;

Future<void> _start() async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: 'AIzaSyCFhJAkV1NR2tHzxAYCxz0PWQ3WwMmbsB4',
        appId: '1:542395764950:android:b2494401dc227fdb503977',
        messagingSenderId: '542395764950',
        projectId: 'lunar-suporte',
      ),
    );
  }
  // espera o login salvo voltar antes de criar um anônimo, para não trocar a conta
  final auth = FirebaseAuth.instance;
  if (await auth.authStateChanges().first == null) await auth.signInAnonymously();
}

/// Uma única inicialização para o Suporte e a Comunidade. Devolve o id do usuário.
Future<String> entrar() async {
  final running = _init ??= _start();
  try {
    await running;
    if (FirebaseAuth.instance.currentUser == null) await FirebaseAuth.instance.signInAnonymously();
    return FirebaseAuth.instance.currentUser!.uid;
  } catch (_) {
    _init = null; // permite tentar de novo
    rethrow;
  }
}
