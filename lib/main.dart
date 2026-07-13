import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import 'reminder_service.dart';
import 'step_sync.dart';

const supabaseUrl = 'https://pjpbwtpdqaylaceokkco.supabase.co';
const supabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBqcGJ3dHBkcWF5bGFjZW9ra2NvIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Nzg5NDk0MTMsImV4cCI6MjA5NDUyNTQxM30.FGy2lJs4wL5nPFherormXjBk1m87aH7-T1zG2xIh4SU';

const purple = Color(0xFF4B2E83);
const purpleLight = Color(0xFF7B52B3);
const purplePale = Color(0xFFEEE9F8);
const pink = Color(0xFFE8357A);
const gold = Color(0xFFF5A623);
const green = Color(0xFF1D9E75);
const red = Color(0xFFE24B4A);
const appBg = Color(0xFFF7F6F9);
const border = Color(0xFFE8E4F0);
const text = Color(0xFF1A1A2E);
const muted = Color(0xFF888888);

final defaultChallengeStart = DateTime(2026, 7, 1);
final defaultChallengeEnd = DateTime(2026, 7, 31);
const defaultStepGoal = 10000;
const defaultWaterGoalCups = 13;
const defaultWaterCupMl = 200;
const defaultReminderHour = 20;
const feedPageSize = 10;

final db = Supabase.instance.client;
final nzDate = DateFormat('yyyy-MM-dd');
final prettyDate = DateFormat('EEEE, d MMMM yyyy', 'en_NZ');
final shortDate = DateFormat('d MMM yyyy', 'en_NZ');

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'en_NZ';
  await initializeDateFormatting('en_NZ');
  try {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabaseAnonKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
            ? const NativeAuthLocalStorage('sb-pjpbwtpdqaylaceokkco-auth-token')
            : null,
        pkceAsyncStorage:
            !kIsWeb && defaultTargetPlatform == TargetPlatform.android
            ? const NativePkceStorage()
            : null,
      ),
    ).timeout(const Duration(seconds: 15));
  } catch (error) {
    runApp(StartupErrorApp(message: _friendlyError(error)));
    return;
  }
  runApp(const BbsniApp());
  unawaited(_initializeOptionalServices());
}

const _nativeStorageChannel = MethodChannel('bbsni/native_storage');

class NativeAuthLocalStorage extends LocalStorage {
  const NativeAuthLocalStorage(this.key);

  final String key;

  @override
  Future<void> initialize() async {
    await _nativeStorageChannel.invokeMethod<bool>('contains', {'key': key});
  }

  @override
  Future<bool> hasAccessToken() async =>
      await _nativeStorageChannel.invokeMethod<bool>('contains', {
        'key': key,
      }) ??
      false;

  @override
  Future<String?> accessToken() =>
      _nativeStorageChannel.invokeMethod<String>('getString', {'key': key});

  @override
  Future<void> removePersistedSession() =>
      _nativeStorageChannel.invokeMethod<void>('remove', {'key': key});

  @override
  Future<void> persistSession(String persistSessionString) =>
      _nativeStorageChannel.invokeMethod<void>('setString', {
        'key': key,
        'value': persistSessionString,
      });
}

class NativePkceStorage extends GotrueAsyncStorage {
  const NativePkceStorage();

  String _key(String key) => 'pkce_$key';

  @override
  Future<String?> getItem({required String key}) => _nativeStorageChannel
      .invokeMethod<String>('getString', {'key': _key(key)});

  @override
  Future<void> removeItem({required String key}) =>
      _nativeStorageChannel.invokeMethod<void>('remove', {'key': _key(key)});

  @override
  Future<void> setItem({required String key, required String value}) =>
      _nativeStorageChannel.invokeMethod<void>('setString', {
        'key': _key(key),
        'value': value,
      });
}

Future<void> _initializeOptionalServices() async {
  try {
    await initializeReminders().timeout(const Duration(seconds: 10));
  } catch (error) {
    debugPrint('Notification setup skipped: $error');
  }
}

class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 48, color: purple),
                  const SizedBox(height: 16),
                  const Text(
                    'BBSNI could not connect',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: muted),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Check your internet connection, then close and reopen the app.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DailyTask {
  const DailyTask({
    required this.id,
    required this.name,
    required this.note,
    this.needsPhoto = false,
  });

  final String id;
  final String name;
  final String note;
  final bool needsPhoto;
}

const defaultDailyTasks = [
  DailyTask(
    id: 'steps',
    name: 'Daily steps',
    note: 'Sync device steps or upload a watch/phone screenshot as proof.',
    needsPhoto: true,
  ),
  DailyTask(
    id: 'water',
    name: '2.5L water intake',
    note: 'No liquid calories - water, black coffee, plain tea only.',
  ),
  DailyTask(
    id: 'protein',
    name: '80-100g protein',
    note: 'Eggs, chicken, tuna, greek yoghurt, cottage cheese, whey.',
  ),
  DailyTask(
    id: 'vegetables',
    name: '1 serving vegetables',
    note: 'Upload a plate photo, lunchbox snap, or smoothie/greens proof.',
    needsPhoto: true,
  ),
  DailyTask(
    id: 'fibre',
    name: '20g+ fibre',
    note:
        'Oats, chia, lentils, beans, kumara, berries, pears, apples, Weet-Bix, and high-fibre wraps all count.',
  ),
  DailyTask(
    id: 'exercise',
    name: '30 mins exercise',
    note: 'Class, walk, swim - anything counts!',
  ),
  DailyTask(
    id: 'noliqcal',
    name: 'No liquid calories / alcohol',
    note: 'No sugary drinks, or alcohol.',
  ),
];

List<DailyTask> dailyTasks = List.of(defaultDailyTasks);
int configuredDefaultStepGoal = defaultStepGoal;
int waterGoalCups = defaultWaterGoalCups;
int waterCupMl = defaultWaterCupMl;
int reminderHour = defaultReminderHour;
String reminderTitle = 'Your daily goals are waiting';
String reminderBody =
    'A few ticks left? Finish your BBSNI list before the day ends.';
int get totalTasks => dailyTasks.length;

class BbsniApp extends StatelessWidget {
  const BbsniApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BBSNI Challenge',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: appBg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: purple,
          primary: purple,
          secondary: pink,
          surface: Colors.white,
        ),
        fontFamily: 'Roboto',
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: appBg,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: purple, width: 2),
          ),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late Future<_GateState> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_GateState> _load() async {
    final user = db.auth.currentUser;
    if (user == null) return const _GateState(null, null);
    try {
      final profile = await _profileFor(user);
      return _GateState(user, profile);
    } catch (e) {
      await db.auth.signOut();
      return _GateState(
        null,
        null,
        'Logged in, but could not load your profile: ${_friendlyError(e)}',
      );
    }
  }

  Future<Map<String, dynamic>?> _profileFor(User user) async {
    final profile = await db
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();
    if (profile != null) return Map<String, dynamic>.from(profile);

    await db.from('profiles').insert({
      'id': user.id,
      'full_name': user.userMetadata?['full_name'] ?? 'Member',
      'email': user.email,
      'approved': false,
      'penalty_points': 0,
      'streak': 0,
    });
    return {
      'id': user.id,
      'full_name': user.userMetadata?['full_name'] ?? 'Member',
      'email': user.email,
      'approved': false,
      'penalty_points': 0,
      'streak': 0,
    };
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_GateState>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final state = snapshot.data!;
        if (state.user == null) {
          return AuthScreen(onChanged: _reload, initialMessage: state.error);
        }
        if (state.profile?['approved'] != true) {
          return PendingScreen(onSignedOut: _reload);
        }
        return ChallengeApp(
          user: state.user!,
          profile: state.profile!,
          onSignedOut: _reload,
        );
      },
    );
  }
}

class _GateState {
  const _GateState(this.user, this.profile, [this.error]);
  final User? user;
  final Map<String, dynamic>? profile;
  final String? error;
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({required this.onChanged, this.initialMessage, super.key});

  final VoidCallback onChanged;
  final String? initialMessage;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final loginEmail = TextEditingController();
  final loginPassword = TextEditingController();
  final signupName = TextEditingController();
  final signupEmail = TextEditingController();
  final signupPassword = TextEditingController();
  final resetEmail = TextEditingController();
  String mode = 'login';
  String message = '';
  bool messageIsError = false;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    message = widget.initialMessage ?? '';
    messageIsError = widget.initialMessage != null;
  }

  @override
  void dispose() {
    loginEmail.dispose();
    loginPassword.dispose();
    signupName.dispose();
    signupEmail.dispose();
    signupPassword.dispose();
    resetEmail.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (loginEmail.text.trim().isEmpty || loginPassword.text.isEmpty) {
      _show('Enter your email and password first.', true);
      return;
    }
    setState(() {
      busy = true;
      message = 'Logging in...';
      messageIsError = false;
    });
    try {
      await db.auth.signInWithPassword(
        email: loginEmail.text.trim(),
        password: loginPassword.text,
      );
      widget.onChanged();
    } on AuthException catch (e) {
      _show(e.message, true);
    } on PostgrestException catch (e) {
      _show('Database/profile error: ${e.message}', true);
    } catch (e) {
      _show('Something went wrong: ${_friendlyError(e)}', true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _signup() async {
    if (signupName.text.trim().isEmpty ||
        signupEmail.text.trim().isEmpty ||
        signupPassword.text.isEmpty) {
      _show('Please fill in all fields.', true);
      return;
    }
    setState(() => busy = true);
    try {
      await db.auth.signUp(
        email: signupEmail.text.trim(),
        password: signupPassword.text,
        data: {'full_name': signupName.text.trim()},
      );
      _show(
        'Signup sent! Andi will approve you shortly. Check your email to confirm your address first.',
        false,
      );
    } on AuthException catch (e) {
      _show(e.message, true);
    } on PostgrestException catch (e) {
      _show('Database/profile error: ${e.message}', true);
    } catch (e) {
      _show('Signup failed: ${_friendlyError(e)}', true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _resetPassword() async {
    setState(() => busy = true);
    try {
      await db.auth.resetPasswordForEmail(resetEmail.text.trim());
      _show('Reset link sent! Check your email.', false);
    } on AuthException catch (e) {
      _show(e.message, true);
    } catch (e) {
      _show('Reset failed: ${_friendlyError(e)}', true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _show(String text, bool isError) {
    setState(() {
      message = text;
      messageIsError = isError;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: AppCard(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandHeader(subtitle: '312 Fortitude Challenge'),
                    const SizedBox(height: 18),
                    if (mode == 'login') _loginForm(),
                    if (mode == 'signup') _signupForm(),
                    if (mode == 'reset') _resetForm(),
                    if (message.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      StatusMessage(message: message, isError: messageIsError),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _loginForm() {
    return Column(
      children: [
        TextField(
          controller: loginEmail,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(hintText: 'Email address'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: loginPassword,
          obscureText: true,
          onSubmitted: (_) => _login(),
          decoration: const InputDecoration(hintText: 'Password'),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: busy ? 'Working...' : 'Log in',
          onPressed: busy ? null : _login,
        ),
        TextButton(
          onPressed: () => setState(() {
            mode = 'signup';
            message = '';
          }),
          child: const Text('No account? Sign up'),
        ),
        TextButton(
          onPressed: () => setState(() {
            mode = 'reset';
            message = '';
          }),
          child: const Text('Forgot password?'),
        ),
      ],
    );
  }

  Widget _signupForm() {
    return Column(
      children: [
        TextField(
          controller: signupName,
          decoration: const InputDecoration(hintText: 'Your first name'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: signupEmail,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(hintText: 'Email address'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: signupPassword,
          obscureText: true,
          decoration: const InputDecoration(
            hintText: 'Choose a password (min 6 chars)',
          ),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: busy ? 'Working...' : 'Sign up',
          onPressed: busy ? null : _signup,
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Text(
            'Andi will approve your account before you can log in.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: muted),
          ),
        ),
        TextButton(
          onPressed: () => setState(() {
            mode = 'login';
            message = '';
          }),
          child: const Text('Already have an account? Log in'),
        ),
      ],
    );
  }

  Widget _resetForm() {
    return Column(
      children: [
        TextField(
          controller: resetEmail,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(hintText: 'Email address'),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: busy ? 'Working...' : 'Send reset link',
          onPressed: busy ? null : _resetPassword,
        ),
        TextButton(
          onPressed: () => setState(() {
            mode = 'login';
            message = '';
          }),
          child: const Text('Back to login'),
        ),
      ],
    );
  }
}

class PendingScreen extends StatelessWidget {
  const PendingScreen({required this.onSignedOut, super.key});

  final VoidCallback onSignedOut;

  Future<void> _logout() async {
    await db.auth.signOut();
    onSignedOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: AppCard(
                padding: const EdgeInsets.fromLTRB(20, 30, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Almost!',
                      style: TextStyle(
                        color: purple,
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Your signup is pending approval.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      "Andi will approve you shortly. You'll get an email when you're in.",
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: muted, height: 1.5),
                    ),
                    const SizedBox(height: 24),
                    PrimaryButton(label: 'Sign out', onPressed: _logout),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ChallengeApp extends StatefulWidget {
  const ChallengeApp({
    required this.user,
    required this.profile,
    required this.onSignedOut,
    super.key,
  });

  final User user;
  final Map<String, dynamic> profile;
  final VoidCallback onSignedOut;

  @override
  State<ChallengeApp> createState() => _ChallengeAppState();
}

class _ChallengeAppState extends State<ChallengeApp> {
  int tab = 0;
  late Map<String, dynamic> profile;
  late DateTime selectedDate;
  Map<String, dynamic> todayLog = {};
  List<Map<String, dynamic>> profiles = [];
  List<Map<String, dynamic>> todayLogs = [];
  List<Map<String, dynamic>> penaltySettlements = [];
  List<Map<String, dynamic>> mobilityVideos = [];
  List<Map<String, dynamic>> mobilitySessions = [];
  List<Map<String, dynamic>> feedPosts = [];
  List<Map<String, dynamic>> chatMessages = [];
  Map<String, List<Map<String, dynamic>>> comments = {};
  Map<String, List<Map<String, dynamic>>> reactions = {};
  Map<String, List<Map<String, dynamic>>> chatReactions = {};
  bool loading = true;
  bool feedHasNew = false;
  bool infoOpen = false;
  Timer? chatRefreshTimer;
  Timer? typingStopTimer;
  Timer? typingExpiryTimer;
  RealtimeChannel? chatChannel;
  final chatScroll = ScrollController();
  final typingMembers = <String, Map<String, dynamic>>{};
  final blockedUserIds = <String>{};
  Map<String, dynamic>? replyingTo;
  bool broadcastingTyping = false;
  String dailyDose = 'Loading your motivation...';
  String feedFilter = 'all';
  int feedPage = 0;
  final feedCaption = TextEditingController();
  final feedRecipe = TextEditingController();
  final chatInput = TextEditingController();
  final commentControllers = <String, TextEditingController>{};
  XFile? selectedFeedPhoto;
  bool syncingSteps = false;
  DateTime challengeStart = defaultChallengeStart;
  DateTime challengeEnd = defaultChallengeEnd;
  double penaltyAmount = 2;
  String penaltyUnit = r'$';
  String penaltyUnitPosition = 'prefix';
  String penaltyBoardTitle = 'Current punishment fund';
  String penaltyDescription = 'Mid-year kava & drinks woop woop.';
  String penaltyMemberSuffix = 'owed to the squad';
  int mobilityGoalMinutes = 60;
  String mobilityTitle = 'Weekly Mobility Goal';
  String mobilityDescription =
      'Choose a follow-along session and build your mobility minutes.';

  String get todayStr => nzDate.format(DateTime.now());
  String get selectedDateStr => nzDate.format(selectedDate);

  @override
  void initState() {
    super.initState();
    profile = Map<String, dynamic>.from(widget.profile);
    selectedDate = DateTime.now();
    _loadApp();
    _setupChatRealtime();
  }

  @override
  void dispose() {
    feedCaption.dispose();
    feedRecipe.dispose();
    chatInput.dispose();
    chatScroll.dispose();
    chatRefreshTimer?.cancel();
    typingStopTimer?.cancel();
    typingExpiryTimer?.cancel();
    if (chatChannel != null) db.removeChannel(chatChannel!);
    for (final controller in commentControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadApp() async {
    setState(() => loading = true);
    try {
      await _refreshProfile();
      try {
        await _loadBlocks();
      } catch (error) {
        debugPrint('Could not load blocked members: $error');
      }
      await _loadChallengeSettings();
      try {
        await _applyMissedTaskPenalties();
      } catch (error) {
        debugPrint('Could not refresh penalties: $error');
      }
      await Future.wait([
        _loadTodayLog(),
        _loadDailyDose(),
        _loadMobilityGoal(),
        _checkNewFeedPosts(),
      ]).timeout(const Duration(seconds: 20));
    } catch (error) {
      debugPrint('App refresh completed with an error: $error');
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _snack('Some information could not be loaded. Pull down to retry.');
          }
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
    try {
      await _refreshGoalReminders(requestPermission: true);
    } catch (error) {
      debugPrint('Could not schedule reminders: $error');
    }
  }

  Future<void> _refreshGoalReminders({bool requestPermission = false}) async {
    if (selectedDateStr != todayStr) return;
    if (requestPermission) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('bbsni_notification_permission_asked') != true) {
        await requestReminderPermission();
        await prefs.setBool('bbsni_notification_permission_asked', true);
      }
    }
    await scheduleGoalReminders(
      todayComplete: _countTasks(todayLog) == totalTasks,
      hour: reminderHour,
      title: reminderTitle,
      body: reminderBody,
    );
  }

  Future<void> _refreshProfile() async {
    final row = await db
        .from('profiles')
        .select()
        .eq('id', widget.user.id)
        .maybeSingle();
    if (row != null) profile = Map<String, dynamic>.from(row);
  }

  Future<void> _loadChallengeSettings() async {
    try {
      final row = await db
          .from('challenge_settings')
          .select()
          .eq('id', 1)
          .maybeSingle();
      if (row == null) return;

      final start = DateTime.tryParse('${row['start_date']}');
      final end = DateTime.tryParse('${row['end_date']}');
      if (start == null || end == null || end.isBefore(start)) return;

      challengeStart = DateTime(start.year, start.month, start.day);
      challengeEnd = DateTime(end.year, end.month, end.day);

      configuredDefaultStepGoal = _positiveInt(
        row['default_step_goal'],
        defaultStepGoal,
      );
      waterGoalCups = _positiveInt(
        row['water_goal_cups'],
        defaultWaterGoalCups,
      );
      waterCupMl = _positiveInt(row['water_cup_ml'], defaultWaterCupMl);
      reminderHour = _boundedInt(
        row['reminder_hour'],
        defaultReminderHour,
        0,
        23,
      );
      reminderTitle = _nonEmptyString(
        row['reminder_title'],
        'Your daily goals are waiting',
      );
      reminderBody = _nonEmptyString(
        row['reminder_body'],
        'A few ticks left? Finish your BBSNI list before the day ends.',
      );
      penaltyAmount = _positiveDouble(row['penalty_amount'], 2);
      penaltyUnit = _nonEmptyString(row['penalty_unit'], r'$');
      penaltyUnitPosition = row['penalty_unit_position'] == 'suffix'
          ? 'suffix'
          : 'prefix';
      penaltyBoardTitle = _nonEmptyString(
        row['penalty_board_title'],
        'Current punishment fund',
      );
      penaltyDescription = _nonEmptyString(
        row['penalty_description'],
        'Mid-year kava & drinks woop woop.',
      );
      penaltyMemberSuffix = _nonEmptyString(
        row['penalty_member_suffix'],
        'owed to the squad',
      );
      mobilityGoalMinutes = _positiveInt(row['mobility_goal_minutes'], 60);
      mobilityTitle = _nonEmptyString(
        row['mobility_title'],
        'Weekly Mobility Goal',
      );
      mobilityDescription = _nonEmptyString(
        row['mobility_description'],
        'Choose a follow-along session and build your mobility minutes.',
      );
      dailyTasks = _configuredTasks(row['daily_tasks']);
    } catch (error) {
      debugPrint('Using fallback challenge dates: $error');
    }
  }

  Future<void> _loadBlocks() async {
    final rows = _rows(
      await db
          .from('user_blocks')
          .select('blocked_user_id')
          .eq('blocker_id', widget.user.id),
    );
    blockedUserIds
      ..clear()
      ..addAll(rows.map((row) => '${row['blocked_user_id']}'));
    if (mounted) setState(() {});
  }

  Future<void> _loadTodayLog() async {
    final row = await db
        .from('daily_logs')
        .select()
        .eq('user_id', widget.user.id)
        .eq('log_date', selectedDateStr)
        .maybeSingle();
    if (mounted) {
      setState(() {
        todayLog = row == null ? {} : Map<String, dynamic>.from(row);
      });
    }
  }

  Future<void> _loadDailyDose() async {
    final row = await db
        .from('daily_doses')
        .select('message')
        .eq('dose_date', todayStr)
        .maybeSingle();
    if (mounted) {
      setState(() {
        dailyDose = row == null
            ? '"No daily dose yet. Andi is probably making coffee."'
            : '"${row['message']}"';
      });
    }
  }

  DateTime get _mobilityWeekStart {
    final now = DateTime.now();
    final monday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - DateTime.monday));
    return monday.isBefore(challengeStart) ? challengeStart : monday;
  }

  DateTime get _mobilityWeekEnd {
    final sunday = _mobilityWeekStart.add(const Duration(days: 6));
    return sunday.isAfter(challengeEnd) ? challengeEnd : sunday;
  }

  Future<void> _loadMobilityGoal() async {
    try {
      final videoRows = await db
          .from('mobility_videos')
          .select()
          .eq('active', true)
          .order('sort_order')
          .order('duration_minutes');
      final sessionRows = await db
          .from('mobility_sessions')
          .select()
          .eq('week_start', nzDate.format(_mobilityWeekStart))
          .eq('week_end', nzDate.format(_mobilityWeekEnd));
      final profileRows = await db
          .from('profiles')
          .select()
          .eq('approved', true);
      if (!mounted) return;
      setState(() {
        mobilityVideos = _rows(videoRows);
        mobilitySessions = _rows(sessionRows);
        profiles = _rows(profileRows);
      });
    } catch (error) {
      debugPrint('Could not load mobility goal: $error');
    }
  }

  num _mobilityMinutesFor(String userId) => mobilitySessions
      .where((row) => '${row['user_id']}' == userId)
      .fold<num>(0, (sum, row) {
        final seconds = _num(row['credited_seconds']);
        return sum +
            (seconds > 0 ? seconds / 60 : _num(row['credited_minutes']));
      });

  Future<void> _openMobilityVideo(Map<String, dynamic> video) async {
    final videoId = _youtubeVideoId('${video['youtube_url']}');
    if (videoId == null) {
      _snack('This mobility video link is not valid.');
      return;
    }
    final durationMinutes = _positiveInt(video['duration_minutes'], 5);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => MobilityPlayerDialog(
        title: '${video['title']}',
        videoId: videoId,
        durationMinutes: durationMinutes,
        onSave: (watchedSeconds, completed) async {
          final creditedSeconds = completed
              ? durationMinutes * 60
              : watchedSeconds;
          final creditedMinutes = max(1, creditedSeconds ~/ 60);
          await db.from('mobility_sessions').insert({
            'user_id': widget.user.id,
            'video_id': video['id'],
            'week_start': nzDate.format(_mobilityWeekStart),
            'week_end': nzDate.format(_mobilityWeekEnd),
            'watched_seconds': watchedSeconds,
            'credited_seconds': creditedSeconds,
            'credited_minutes': creditedMinutes,
          });
          await db.from('feed_posts').insert({
            'user_id': widget.user.id,
            'full_name': profile['full_name'],
            'type': 'mobility',
            'caption': completed
                ? 'Completed $durationMinutes minutes of mobility: ${video['title']}.'
                : 'Logged ${_minutesLabel(watchedSeconds / 60)} of mobility: ${video['title']}.',
            'image_url': null,
            'recipe_url': video['youtube_url'],
          });
          await _loadMobilityGoal();
        },
      ),
    );
  }

  Future<void> _loadSquadPage() async {
    setState(() => loading = true);
    final profileRows = await db
        .from('profiles')
        .select()
        .eq('approved', true)
        .order('streak', ascending: false);
    final logRows = await db
        .from('daily_logs')
        .select()
        .eq('log_date', todayStr);
    final settlementRows = await db
        .from('penalty_settlements')
        .select()
        .eq('challenge_start', nzDate.format(challengeStart))
        .eq('challenge_end', nzDate.format(challengeEnd));
    if (mounted) {
      setState(() {
        profiles = _rows(profileRows);
        todayLogs = _rows(logRows);
        penaltySettlements = _rows(settlementRows);
        loading = false;
      });
    }
  }

  num _settledPenaltyFor(String userId) => penaltySettlements
      .where((row) => '${row['user_id']}' == userId)
      .fold<num>(0, (sum, row) => sum + _num(row['quantity']));

  Future<void> _settlePenalty() async {
    final missedTasks = _num(profile['penalty_points']);
    final owed = missedTasks * penaltyAmount;
    final settled = _settledPenaltyFor(widget.user.id);
    final remaining = max<num>(0, owed - settled);
    if (remaining <= 0) {
      _snack('Your penalty is already fully settled.');
      return;
    }

    final amountController = TextEditingController();
    final noteController = TextEditingController();
    XFile? proof;
    var submitting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Settle penalty'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${_formatPenaltyFromAmount(remaining)} remaining'),
                const SizedBox(height: 12),
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Amount completed ($penaltyUnit)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteController,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: submitting
                      ? null
                      : () async {
                          final picked = await ImagePicker().pickImage(
                            source: ImageSource.gallery,
                            imageQuality: 88,
                          );
                          if (picked != null) {
                            setDialogState(() => proof = picked);
                          }
                        },
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(
                    proof == null ? 'Add proof photo' : 'Proof photo selected',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final quantity = double.tryParse(
                        amountController.text.trim(),
                      );
                      if (quantity == null || quantity <= 0) {
                        _snack('Enter the amount you completed.');
                        return;
                      }
                      if (quantity > remaining + 0.0001) {
                        _snack('That is more than your remaining penalty.');
                        return;
                      }
                      if (proof == null) {
                        _snack('Please add a proof photo.');
                        return;
                      }

                      setDialogState(() => submitting = true);
                      try {
                        final bytes = await proof!.readAsBytes();
                        final path =
                            '${widget.user.id}/penalties/${DateTime.now().millisecondsSinceEpoch}.jpg';
                        await db.storage
                            .from('task-photos')
                            .uploadBinary(
                              path,
                              bytes,
                              fileOptions: const FileOptions(upsert: false),
                            );
                        await db.from('penalty_settlements').insert({
                          'user_id': widget.user.id,
                          'challenge_start': nzDate.format(challengeStart),
                          'challenge_end': nzDate.format(challengeEnd),
                          'quantity': quantity,
                          'proof_path': path,
                          'note': noteController.text.trim().isEmpty
                              ? null
                              : noteController.text.trim(),
                        });
                        await _createAutoFeedPost(
                          type: 'penalty',
                          caption:
                              'Settled ${_formatPenaltyFromAmount(quantity)} of their penalty.',
                          imagePath: path,
                        );
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                        }
                        _snack('Penalty proof submitted.');
                        await _loadSquadPage();
                      } catch (error) {
                        setDialogState(() => submitting = false);
                        _snack(_friendlyError(error));
                      }
                    },
              child: Text(submitting ? 'Submitting...' : 'Submit proof'),
            ),
          ],
        ),
      ),
    );
    amountController.dispose();
    noteController.dispose();
  }

  Future<void> _checkNewFeedPosts() async {
    final latest = await db
        .from('feed_posts')
        .select('created_at')
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (latest == null) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final lastSeen = prefs.getString('bbsni_last_feed_seen');
    if (lastSeen == null ||
        DateTime.parse(
          latest['created_at'],
        ).isAfter(DateTime.parse(lastSeen))) {
      if (mounted) setState(() => feedHasNew = true);
    }
  }

  Future<void> _loadFeed({bool loadMore = false}) async {
    if (!loadMore) {
      setState(() {
        feedPage = 0;
        feedPosts = [];
        comments = {};
        reactions = {};
      });
    }

    dynamic query = db.from('feed_posts').select();
    if (feedFilter != 'all') {
      query = query.eq('type', feedFilter);
    }

    final todayStart = DateTime.parse('${todayStr}T00:00:00+12:00');
    final tomorrowStart = todayStart.add(const Duration(days: 1));

    if (!loadMore) {
      query = query
          .gte('created_at', todayStart.toIso8601String())
          .lt('created_at', tomorrowStart.toIso8601String());
    } else {
      query = query.lt('created_at', todayStart.toIso8601String());
    }

    final fetchedRows = _rows(
      await query
          .order('created_at', ascending: false)
          .range(feedPage * feedPageSize, ((feedPage + 1) * feedPageSize) - 1),
    );
    final rows = fetchedRows
        .where((row) => !blockedUserIds.contains('${row['user_id']}'))
        .toList();
    final nextPosts = loadMore ? [...feedPosts, ...rows] : rows;

    for (final post in rows) {
      final id = '${post['id']}';
      reactions[id] = _rows(
        await db.from('feed_reactions').select().eq('post_id', id),
      );
      comments[id] = _rows(
        await db
            .from('feed_comments')
            .select()
            .eq('post_id', id)
            .order('created_at'),
      ).where((row) => !blockedUserIds.contains('${row['user_id']}')).toList();
    }

    if (mounted) {
      setState(() {
        feedPosts = nextPosts;
        if (loadMore) feedPage++;
      });
    }
  }

  Future<void> _changeTab(int index) async {
    setState(() => tab = index);
    _setChatRefresh(index == 4);
    if (index == 1) await _loadSquadPage();
    if (index == 2) await _loadMobilityGoal();
    if (index == 3) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'bbsni_last_feed_seen',
        DateTime.now().toIso8601String(),
      );
      setState(() => feedHasNew = false);
      await _loadFeed();
    }
    if (index == 4) await _loadChat();
  }

  void _setChatRefresh(bool enabled) {
    chatRefreshTimer?.cancel();
    chatRefreshTimer = null;
    if (!enabled) return;
    chatRefreshTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted && tab == 4) _loadChat();
    });
  }

  Future<void> _changeSelectedDay(int offset) async {
    setState(() {
      selectedDate = selectedDate.add(Duration(days: offset));
    });
    await _loadTodayLog();
  }

  Future<void> _toggleTask(DailyTask task) async {
    final done = todayLog['${task.id}_done'] == true;
    if (task.id == 'steps' && !done) {
      await _syncSteps();
      return;
    }
    if (!done && task.needsPhoto) {
      await _uploadProof(task.id);
      return;
    }
    todayLog['${task.id}_done'] = !done;
    setState(() {});
    await _saveDailyLog({'${task.id}_done': !done});
    await _markDailyCompletion();
    await _applyMissedTaskPenalties();
  }

  Future<void> _syncSteps() async {
    if (syncingSteps) return;
    setState(() => syncingSteps = true);
    try {
      final result = await fetchDeviceStepsForDay(selectedDate);
      if (!result.ok) {
        _snack(result.error ?? 'Could not sync steps.');
        return;
      }

      final goal = _stepGoal;
      final done = result.steps >= goal;
      todayLog['steps_count'] = result.steps;
      todayLog['steps_source'] = result.source;
      todayLog['steps_synced_at'] = DateTime.now().toIso8601String();
      todayLog['steps_done'] = done;
      setState(() {});

      await _saveDailyLog({
        'steps_count': result.steps,
        'steps_source': result.source,
        'steps_synced_at': DateTime.now().toIso8601String(),
        'steps_done': done,
      });
      await _markDailyCompletion();
      await _applyMissedTaskPenalties();

      _snack(
        done
            ? 'Steps synced: ${_formatInt(result.steps)} / ${_formatInt(goal)}.'
            : 'Steps synced: ${_formatInt(result.steps)} / ${_formatInt(goal)} so far.',
      );
    } finally {
      if (mounted) setState(() => syncingSteps = false);
    }
  }

  Future<void> _updateWater(String action) async {
    var cups = _num(todayLog['water_cups']).toInt();
    if (action == 'plus') cups++;
    if (action == 'minus') cups--;
    cups = max(0, min(waterGoalCups, cups));
    todayLog['water_cups'] = cups;
    todayLog['water_done'] = cups >= waterGoalCups;
    setState(() {});
    await _saveDailyLog({
      'water_cups': cups,
      'water_done': cups >= waterGoalCups,
    });
    await _markDailyCompletion();
    await _applyMissedTaskPenalties();
  }

  Future<void> _saveDailyLog(Map<String, dynamic> values) async {
    final existing = await db
        .from('daily_logs')
        .select('id')
        .eq('user_id', widget.user.id)
        .eq('log_date', selectedDateStr)
        .maybeSingle();
    final update = {
      'user_id': widget.user.id,
      'log_date': selectedDateStr,
      ...values,
    };
    if (existing != null) {
      await db.from('daily_logs').update(update).eq('id', existing['id']);
    } else {
      await db.from('daily_logs').insert(update);
    }
    await _loadTodayLog();
  }

  Future<void> _markDailyCompletion() async {
    final doneCount = _countTasks(todayLog);
    final existing = await db
        .from('daily_logs')
        .select('id, completed_at')
        .eq('user_id', widget.user.id)
        .eq('log_date', selectedDateStr)
        .maybeSingle();
    if (existing == null) return;
    if (doneCount == totalTasks && existing['completed_at'] == null) {
      await db
          .from('daily_logs')
          .update({'completed_at': DateTime.now().toIso8601String()})
          .eq('id', existing['id']);
    }
    if (doneCount < totalTasks && existing['completed_at'] != null) {
      await db
          .from('daily_logs')
          .update({'completed_at': null})
          .eq('id', existing['id']);
    }
    await _refreshGoalReminders();
  }

  Future<void> _applyMissedTaskPenalties() async {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    if (yesterday.isBefore(challengeStart)) return;
    final lastPenaltyDate = yesterday.isAfter(challengeEnd)
        ? challengeEnd
        : yesterday;
    final dates = <String>[];
    for (
      var d = challengeStart;
      !d.isAfter(lastPenaltyDate);
      d = d.add(const Duration(days: 1))
    ) {
      dates.add(nzDate.format(d));
    }

    final logs = _rows(
      await db
          .from('daily_logs')
          .select()
          .eq('user_id', widget.user.id)
          .inFilter('log_date', dates),
    );
    final byDate = {for (final log in logs) '${log['log_date']}': log};
    var missed = 0;
    var completed = 0;
    for (final date in dates) {
      final count = _countTasks(byDate[date]);
      missed += totalTasks - count;
      if (count == totalTasks) completed++;
    }
    await db
        .from('profiles')
        .update({'penalty_points': missed, 'streak': completed})
        .eq('id', widget.user.id);
    profile['penalty_points'] = missed;
    profile['streak'] = completed;
    if (mounted) setState(() {});
  }

  Future<void> _uploadProof(String type) async {
    XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
      );
    } on MissingPluginException {
      _snack('Photo access is not available in this Android build.');
      return;
    } catch (error) {
      _snack(_friendlyError(error));
      return;
    }
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final path =
        '${widget.user.id}/$selectedDateStr/${type}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await db.storage
        .from('task-photos')
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true),
        );

    if (type == 'weekly') {
      await _createAutoFeedPost(
        type: type,
        caption: 'Uploaded weekly challenge proof.',
        imagePath: path,
      );
      return;
    }

    await _createAutoFeedPost(
      type: type,
      caption: 'Completed a photo proof task.',
      imagePath: path,
    );
    await _saveDailyLog({'${type}_done': true, '${type}_photo': path});
    await _markDailyCompletion();
    await _applyMissedTaskPenalties();
  }

  Future<void> _createAutoFeedPost({
    required String type,
    required String caption,
    required String imagePath,
  }) async {
    final imageUrl = db.storage.from('task-photos').getPublicUrl(imagePath);
    await db.from('feed_posts').insert({
      'user_id': widget.user.id,
      'full_name': profile['full_name'],
      'type': type,
      'caption': caption,
      'image_url': imageUrl,
      'recipe_url': null,
    });
  }

  Future<void> _pickFeedPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
      );
      setState(() => selectedFeedPhoto = picked);
    } on MissingPluginException {
      _snack('Photo access is not available in this Android build.');
    } catch (error) {
      _snack(_friendlyError(error));
    }
  }

  Future<void> _createFeedPost() async {
    final caption = feedCaption.text.trim();
    final recipeUrl = feedRecipe.text.trim();
    if (caption.isEmpty && recipeUrl.isEmpty && selectedFeedPhoto == null) {
      _snack('Add a caption, photo, or recipe link first.');
      return;
    }

    String? imageUrl;
    if (selectedFeedPhoto != null) {
      final bytes = await selectedFeedPhoto!.readAsBytes();
      final cleanName = selectedFeedPhoto!.name.replaceAll(
        RegExp(r'[^A-Za-z0-9_.-]'),
        '_',
      );
      final path =
          '${widget.user.id}/${DateTime.now().millisecondsSinceEpoch}_$cleanName';
      await db.storage
          .from('feed-uploads')
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );
      imageUrl = db.storage.from('feed-uploads').getPublicUrl(path);
    }

    await db.from('feed_posts').insert({
      'user_id': widget.user.id,
      'full_name': profile['full_name'],
      'type': 'general',
      'caption': caption,
      'image_url': imageUrl,
      'recipe_url': recipeUrl.isEmpty ? null : recipeUrl,
    });

    feedCaption.clear();
    feedRecipe.clear();
    setState(() => selectedFeedPhoto = null);
    _snack('Posted!');
    await _loadFeed();
  }

  Future<void> _reactToPost(String postId, String emoji) async {
    final existing = await db
        .from('feed_reactions')
        .select()
        .eq('post_id', postId)
        .eq('user_id', widget.user.id)
        .eq('emoji', emoji)
        .maybeSingle();
    if (existing != null) {
      await db.from('feed_reactions').delete().eq('id', existing['id']);
    } else {
      await db.from('feed_reactions').insert({
        'post_id': postId,
        'user_id': widget.user.id,
        'full_name': profile['full_name'],
        'emoji': emoji,
      });
    }
    await _loadFeed();
  }

  Future<void> _addComment(String postId) async {
    final controller = commentControllers[postId];
    final comment = controller?.text.trim() ?? '';
    if (comment.isEmpty) return;
    await db.from('feed_comments').insert({
      'post_id': postId,
      'user_id': widget.user.id,
      'full_name': profile['full_name'],
      'comment': comment,
    });
    controller?.clear();
    comments[postId] = _rows(
      await db
          .from('feed_comments')
          .select()
          .eq('post_id', postId)
          .order('created_at'),
    );
    if (mounted) setState(() {});
  }

  Future<void> _loadChat() async {
    final rows =
        _rows(
              await db
                  .from('chat_messages')
                  .select()
                  .order('created_at', ascending: false)
                  .limit(80),
            ).reversed
            .where(
              (message) => !blockedUserIds.contains('${message['user_id']}'),
            )
            .toList();

    final nextReactions = <String, List<Map<String, dynamic>>>{};
    for (final message in rows) {
      final id = '${message['id']}';
      nextReactions[id] = _rows(
        await db.from('chat_reactions').select().eq('message_id', id),
      );
    }

    if (mounted) {
      setState(() {
        chatMessages = rows;
        chatReactions = nextReactions;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!chatScroll.hasClients) return;
        chatScroll.animateTo(
          chatScroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      });
    }
  }

  void _setupChatRealtime() {
    final channel = db.channel('squad-chat');
    chatChannel = channel;
    channel
        .onBroadcast(
          event: 'typing',
          callback: (event) {
            final payload = Map<String, dynamic>.from(
              event['payload'] as Map? ?? const {},
            );
            final userId = '${payload['user_id'] ?? ''}';
            if (userId.isEmpty || userId == widget.user.id) return;
            if (payload['is_typing'] == true) {
              typingMembers[userId] = {
                'name': payload['full_name'] ?? 'Someone',
                'expires_at': DateTime.now().add(const Duration(seconds: 3)),
              };
            } else {
              typingMembers.remove(userId);
            }
            if (mounted) setState(() {});
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_messages',
          callback: _handleChatChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_reactions',
          callback: (_) => _loadChat(),
        )
        .subscribe();

    typingExpiryTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = DateTime.now();
      final before = typingMembers.length;
      typingMembers.removeWhere(
        (_, value) => (value['expires_at'] as DateTime).isBefore(now),
      );
      if (before != typingMembers.length && mounted) setState(() {});
    });
  }

  Future<void> _handleChatChange(PostgresChangePayload payload) async {
    final record = payload.newRecord;
    final isNewMessage =
        payload.eventType == PostgresChangeEvent.insert && record.isNotEmpty;
    if (isNewMessage &&
        record['user_id'] != widget.user.id &&
        !blockedUserIds.contains('${record['user_id']}') &&
        tab != 4) {
      await showChatNotification(
        sender: '${record['full_name'] ?? 'New squad message'}',
        message: '${record['message'] ?? ''}',
      );
    }
    await _loadChat();
  }

  void _onChatChanged(String value) {
    typingStopTimer?.cancel();
    final hasText = value.trim().isNotEmpty;
    if (hasText && !broadcastingTyping) {
      broadcastingTyping = true;
      _broadcastTyping(true);
    }
    if (!hasText) {
      broadcastingTyping = false;
      _broadcastTyping(false);
      return;
    }
    typingStopTimer = Timer(const Duration(milliseconds: 1400), () {
      broadcastingTyping = false;
      _broadcastTyping(false);
    });
  }

  Future<void> _broadcastTyping(bool isTyping) async {
    await chatChannel?.sendBroadcastMessage(
      event: 'typing',
      payload: {
        'user_id': widget.user.id,
        'full_name': profile['full_name'] ?? 'Member',
        'is_typing': isTyping,
      },
    );
  }

  Future<void> _sendChatMessage() async {
    final message = chatInput.text.trim();
    if (message.isEmpty) return;

    chatInput.clear();
    typingStopTimer?.cancel();
    broadcastingTyping = false;
    _broadcastTyping(false);
    await db.from('chat_messages').insert({
      'user_id': widget.user.id,
      'full_name': profile['full_name'] ?? 'Member',
      'message': message,
      'reply_to_id': replyingTo?['id'],
    });
    if (mounted) setState(() => replyingTo = null);
    await _loadChat();
  }

  Future<void> _deleteChatMessage(String messageId) async {
    await db
        .from('chat_messages')
        .delete()
        .eq('id', messageId)
        .eq('user_id', widget.user.id);
    await _loadChat();
  }

  Future<void> _reactToChatMessage(String messageId, String emoji) async {
    final existing = await db
        .from('chat_reactions')
        .select()
        .eq('message_id', messageId)
        .eq('user_id', widget.user.id)
        .eq('emoji', emoji)
        .maybeSingle();

    if (existing != null) {
      await db.from('chat_reactions').delete().eq('id', existing['id']);
    } else {
      await db.from('chat_reactions').insert({
        'message_id': messageId,
        'user_id': widget.user.id,
        'full_name': profile['full_name'] ?? 'Member',
        'emoji': emoji,
      });
    }

    await _loadChat();
  }

  Future<void> _reportContent({
    required String contentType,
    required String contentId,
    required String reportedUserId,
    required String memberName,
  }) async {
    var reason = 'Harassment';
    final details = TextEditingController();
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Report $memberName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Reason',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              DropdownButton<String>(
                value: reason,
                isExpanded: true,
                items:
                    const [
                          'Harassment',
                          'Hate or abuse',
                          'Sexual content',
                          'Spam',
                          'Other',
                        ]
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                onChanged: (value) {
                  if (value != null) setDialogState(() => reason = value);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: details,
                maxLength: 500,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Additional details, optional',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, {
                'reason': reason,
                'details': details.text.trim(),
              }),
              child: const Text('Submit report'),
            ),
          ],
        ),
      ),
    );
    details.dispose();
    if (result == null) return;

    try {
      await db.from('content_reports').insert({
        'reporter_id': widget.user.id,
        'reported_user_id': reportedUserId,
        'content_type': contentType,
        'content_id': contentId,
        'reason': result['reason'],
        'details': result['details']!.isEmpty ? null : result['details'],
      });
      _snack('Report submitted. Thank you for letting us know.');
    } catch (_) {
      _snack('You have already reported this content.');
    }
  }

  Future<void> _blockMember(String userId, String memberName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Block $memberName?'),
        content: Text(
          'Their posts and chat messages will be hidden. You can unblock them later in Account & Safety.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Block'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await db.from('user_blocks').upsert({
      'blocker_id': widget.user.id,
      'blocked_user_id': userId,
    }, onConflict: 'blocker_id,blocked_user_id');
    blockedUserIds.add(userId);
    feedPosts.removeWhere((post) => '${post['user_id']}' == userId);
    chatMessages.removeWhere((message) => '${message['user_id']}' == userId);
    if (mounted) setState(() {});
    _snack('$memberName has been blocked.');
  }

  Future<void> _unblockMember(String userId, String memberName) async {
    await db
        .from('user_blocks')
        .delete()
        .eq('blocker_id', widget.user.id)
        .eq('blocked_user_id', userId);
    blockedUserIds.remove(userId);
    if (mounted) setState(() {});
    _snack('$memberName has been unblocked.');
  }

  Future<void> _showAccountSafety() async {
    var blockedProfiles = <Map<String, dynamic>>[];
    if (blockedUserIds.isNotEmpty) {
      blockedProfiles = _rows(
        await db
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', blockedUserIds.toList()),
      );
    }
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Account & Safety',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.user.email ?? '',
                  style: const TextStyle(color: muted),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Blocked members',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                if (blockedProfiles.isEmpty)
                  const Text(
                    'No blocked members.',
                    style: TextStyle(color: muted),
                  )
                else
                  for (final blocked in blockedProfiles)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.block, color: muted),
                      title: Text('${blocked['full_name'] ?? 'Member'}'),
                      trailing: TextButton(
                        onPressed: () async {
                          await _unblockMember(
                            '${blocked['id']}',
                            '${blocked['full_name'] ?? 'Member'}',
                          );
                          if (sheetContext.mounted) Navigator.pop(sheetContext);
                        },
                        child: const Text('Unblock'),
                      ),
                    ),
                const Divider(height: 28),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.logout),
                  title: const Text('Sign out'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _logout();
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.delete_forever, color: red),
                  title: const Text(
                    'Delete account',
                    style: TextStyle(color: red, fontWeight: FontWeight.w800),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _requestAccountDeletion();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _requestAccountDeletion() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'This requests permanent deletion of your account, challenge history, photos, posts, messages and comments. Deletion will be completed within 7 days and cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep account'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Request deletion'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await db.from('account_deletion_requests').upsert({
      'user_id': widget.user.id,
      'email': widget.user.email,
      'status': 'pending',
      'requested_at': DateTime.now().toIso8601String(),
      'completed_at': null,
    }, onConflict: 'user_id');
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Request received'),
        content: const Text(
          'Your account and associated content will be permanently deleted within 7 days. You will now be signed out.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    await _logout();
  }

  Future<void> _logout() async {
    await db.auth.signOut();
    widget.onSignedOut();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final doneCount = _countTasks(todayLog);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Column(
              children: [
                _Header(progress: _challengeProgress()),
                _NavBar(
                  tab: tab,
                  feedHasNew: feedHasNew,
                  onTap: _changeTab,
                  onAccount: _showAccountSafety,
                ),
                Expanded(
                  child: tab == 4
                      ? _chatPage()
                      : RefreshIndicator(
                          onRefresh: () async {
                            if (tab == 1) return _loadSquadPage();
                            if (tab == 2) return _loadMobilityGoal();
                            if (tab == 3) return _loadFeed();
                            return _loadApp();
                          },
                          child: loading && tab != 0
                              ? ListView(
                                  children: [
                                    SizedBox(height: 220),
                                    Center(child: CircularProgressIndicator()),
                                  ],
                                )
                              : ListView(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    10,
                                    16,
                                    24,
                                  ),
                                  children: [
                                    if (tab == 0) _homePage(doneCount),
                                    if (tab == 1) _squadPage(),
                                    if (tab == 2) _weeklyPage(),
                                    if (tab == 3) _feedPage(),
                                  ],
                                ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _homePage(int doneCount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_greeting()}, ${_firstName()}!',
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: purple,
          ),
        ),
        Text(
          prettyDate.format(selectedDate),
          style: const TextStyle(color: muted, fontSize: 13),
        ),
        const SizedBox(height: 14),
        AppCard(
          color: purple,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Daily dose',
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                dailyDose,
                style: const TextStyle(
                  color: Colors.white,
                  height: 1.45,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _infoPanel(),
        const SizedBox(height: 16),
        Center(child: ProgressRing(done: doneCount)),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: StatCard(
                value: '${profile['streak'] ?? 0}',
                label: 'Perfect days',
                color: purple,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatCard(
                value: '${profile['penalty_points'] ?? 0}',
                label: 'Penalty pts',
                color: red,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const SectionTitle('Daily checklist'),
        _daySwitcher(),
        const SizedBox(height: 8),
        for (final task in dailyTasks) _taskTile(task),
        if (doneCount == totalTasks)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: StatusMessage(
              message: 'All tasks complete! You are an absolute weapon today.',
              isError: false,
            ),
          ),
      ],
    );
  }

  Widget _infoPanel() {
    final progress = _challengeProgress();
    return Column(
      children: [
        InkWell(
          onTap: () => setState(() => infoOpen = !infoOpen),
          borderRadius: BorderRadius.circular(12),
          child: AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Your stats',
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                      Text(
                        'Block ${((progress.currentDay - 1) ~/ 7) + 1}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const CircleAvatar(
                  radius: 14,
                  backgroundColor: purplePale,
                  child: Text(
                    'i',
                    style: TextStyle(
                      color: purple,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (infoOpen) ...[
          const SizedBox(height: 8),
          AppCard(
            child: Column(
              children: [
                InfoRow('Start date', shortDate.format(challengeStart)),
                InfoRow('Party / end date', shortDate.format(challengeEnd)),
                InfoRow('Days in', '${progress.currentDay}'),
                InfoRow(
                  'Days remaining',
                  '${progress.totalDays - progress.currentDay}',
                ),
                InfoRow(
                  'Current weight',
                  profile['current_weight'] == null
                      ? '- kg'
                      : '${profile['current_weight']} kg',
                ),
                InfoRow(
                  'Current penalty',
                  _formatPenalty(_num(profile['penalty_points'])),
                  valueColor: red,
                ),
                const SizedBox(height: 12),
                ProgressLabel(
                  label: 'Challenge progress',
                  value: '${progress.percent}%',
                ),
                LinearProgress(value: progress.percent / 100),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _daySwitcher() {
    final diff = selectedDate
        .difference(DateTime.parse('${todayStr}T00:00:00'))
        .inDays;
    var label = 'Today';
    if (diff == -1) label = 'Yesterday';
    if (diff == 1) label = 'Tomorrow';
    if (diff < -1) label = '${diff.abs()} days ago';
    if (diff > 1) label = 'In $diff days';
    return AppCard(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          SmallButton(
            label: 'Yesterday',
            icon: Icons.chevron_left,
            onPressed: () => _changeSelectedDay(-1),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: purple,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  prettyDate.format(selectedDate),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
          ),
          SmallButton(
            label: 'Tomorrow',
            trailingIcon: Icons.chevron_right,
            onPressed: () => _changeSelectedDay(1),
          ),
        ],
      ),
    );
  }

  Widget _taskTile(DailyTask task) {
    final done = todayLog['${task.id}_done'] == true;
    final taskName = task.id == 'steps'
        ? '${_formatInt(_stepGoal)} steps'
        : task.name;
    final taskNote = task.id == 'steps'
        ? 'Sync Apple Health / Health Connect steps, or upload proof manually.'
        : task.note;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => _toggleTask(task),
        borderRadius: BorderRadius.circular(10),
        child: AppCard(
          color: done ? const Color(0xFFE1F5EE) : Colors.white,
          borderColor: done ? const Color(0xFF9FE1CB) : border,
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: done ? green : Colors.transparent,
                foregroundColor: Colors.white,
                child: done ? const Icon(Icons.check, size: 16) : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      taskName,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: done ? const Color(0xFF0F6E56) : text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      taskNote,
                      style: TextStyle(
                        fontSize: 12,
                        color: done ? green : muted,
                        height: 1.35,
                      ),
                    ),
                    if (task.id == 'steps') _stepsTracker(done),
                    if (task.needsPhoto && !done && task.id != 'steps')
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: MiniAction(
                          label: 'Upload proof photo',
                          onPressed: () => _uploadProof(task.id),
                        ),
                      ),
                    if (done && todayLog['${task.id}_photo'] != null)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text(
                          'Photo uploaded',
                          style: TextStyle(color: green, fontSize: 11),
                        ),
                      ),
                    if (task.id == 'water') _waterTracker(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stepsTracker(bool done) {
    final steps = _num(todayLog['steps_count']).toInt();
    final goal = _stepGoal;
    final pct = goal <= 0 ? 0.0 : min(1.0, steps / goal);
    final source = todayLog['steps_source'];
    final syncedAt = DateTime.tryParse('${todayLog['steps_synced_at'] ?? ''}');

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProgressLabel(
            label: '${_formatInt(steps)} / ${_formatInt(goal)} steps',
            value: '${(pct * 100).round()}%',
          ),
          LinearProgress(value: pct),
          if (source != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Synced from $source${syncedAt == null ? '' : ' at ${DateFormat('h:mm a', 'en_NZ').format(syncedAt)}'}',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ),
          Wrap(
            spacing: 8,
            children: [
              MiniAction(
                label: syncingSteps ? 'Syncing...' : 'Sync device steps',
                onPressed: syncingSteps ? () {} : _syncSteps,
              ),
              if (!done)
                MiniAction(
                  label: 'Upload proof photo',
                  onPressed: () => _uploadProof('steps'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _waterTracker() {
    final cups = _num(todayLog['water_cups']).toInt();
    final ml = cups * waterCupMl;
    final pct = min(1.0, cups / waterGoalCups);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              RoundIconButton(
                icon: Icons.remove,
                onPressed: () => _updateWater('minus'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  '$cups/$waterGoalCups cups',
                  style: const TextStyle(
                    color: purple,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              RoundIconButton(
                icon: Icons.add,
                onPressed: () => _updateWater('plus'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${ml}ml / ${waterGoalCups * waterCupMl}ml - 1 cup = ${waterCupMl}ml',
            style: const TextStyle(fontSize: 11, color: muted),
          ),
          const SizedBox(height: 6),
          LinearProgress(value: pct),
        ],
      ),
    );
  }

  Widget _squadPage() {
    final logsByUser = {for (final log in todayLogs) '${log['user_id']}': log};
    final todaySorted = [...profiles];
    todaySorted.sort((a, b) {
      final aLog = logsByUser['${a['id']}'];
      final bLog = logsByUser['${b['id']}'];
      final aCount = _countTasks(aLog);
      final bCount = _countTasks(bLog);
      final aDone = aCount == totalTasks;
      final bDone = bCount == totalTasks;
      if (aDone && bDone) {
        return _dateOrLate(
          aLog?['completed_at'],
        ).compareTo(_dateOrLate(bLog?['completed_at']));
      }
      if (aDone != bDone) return aDone ? -1 : 1;
      return bCount.compareTo(aCount);
    });

    final penaltyProfiles = [...profiles];
    penaltyProfiles.sort(
      (a, b) => _num(b['penalty_points']).compareTo(_num(a['penalty_points'])),
    );
    final totalPenaltyPoints = penaltyProfiles.fold<num>(
      0,
      (sum, row) => sum + _num(row['penalty_points']),
    );
    final totalPenaltyAmount = totalPenaltyPoints * penaltyAmount;
    final totalSettled = penaltySettlements.fold<num>(
      0,
      (sum, row) => sum + _num(row['quantity']),
    );
    final totalRemaining = max<num>(0, totalPenaltyAmount - totalSettled);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle("Today's squad"),
        for (var i = 0; i < todaySorted.length; i++)
          BoardTile(
            rank: i + 1,
            top: i == 0,
            initials: _initials(todaySorted[i]['full_name']),
            name:
                '${todaySorted[i]['full_name']}${todaySorted[i]['id'] == widget.user.id ? ' (you)' : ''}',
            detail:
                '${_countTasks(logsByUser['${todaySorted[i]['id']}'])}/$totalTasks tasks today - ${todaySorted[i]['streak'] ?? 0} streak',
            score:
                _countTasks(logsByUser['${todaySorted[i]['id']}']) == totalTasks
                ? 'Done!'
                : '${_countTasks(logsByUser['${todaySorted[i]['id']}'])}/$totalTasks',
            positive:
                _countTasks(logsByUser['${todaySorted[i]['id']}']) ==
                totalTasks,
          ),
        const SizedBox(height: 18),
        const SectionTitle('Penalty board'),
        AppCard(
          color: purple,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                penaltyBoardTitle,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _formatPenaltyFromAmount(totalRemaining),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 42,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
              Text(
                '$penaltyDescription\n${_formatPenaltyFromAmount(totalSettled)} settled so far.',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        PrimaryButton(
          label: 'Settle my penalty with proof',
          onPressed: _settlePenalty,
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < penaltyProfiles.length; i++)
          BoardTile(
            initials: _initials(penaltyProfiles[i]['full_name']),
            name: '${penaltyProfiles[i]['full_name']}',
            detail: _penaltyBoardDetail(penaltyProfiles[i]),
            score: _formatPenaltyFromAmount(
              max<num>(
                0,
                _num(penaltyProfiles[i]['penalty_points']) * penaltyAmount -
                    _settledPenaltyFor('${penaltyProfiles[i]['id']}'),
              ),
            ),
            danger: true,
          ),
      ],
    );
  }

  Widget _weeklyPage() {
    final current = _mobilityMinutesFor(widget.user.id);
    final pct = min(1.0, current / mobilityGoalMinutes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Weekly mobility goal'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mobilityTitle,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                mobilityDescription,
                style: const TextStyle(color: muted, height: 1.4),
              ),
              const SizedBox(height: 6),
              Text(
                '${shortDate.format(_mobilityWeekStart)} - ${shortDate.format(_mobilityWeekEnd)}',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 14),
              ProgressLabel(
                label: 'Watched this week',
                value:
                    '${_minutesLabel(current)} / ${_minutesLabel(mobilityGoalMinutes)}',
              ),
              LinearProgress(value: pct),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('Choose a mobility session'),
        if (mobilityVideos.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(
              child: Text(
                'No mobility videos have been added yet.',
                style: TextStyle(color: muted),
              ),
            ),
          )
        else
          for (final video in mobilityVideos) ...[
            AppCard(
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: purplePale,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.self_improvement, color: purple),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${video['title']}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${video['duration_minutes']} minute follow-along',
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'Start mobility video',
                    onPressed: () => _openMobilityVideo(video),
                    icon: const Icon(Icons.play_arrow),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 10),
        const SectionTitle('Mobility leaderboard'),
        for (final row in _mobilityBoardRows()) row,
        const SizedBox(height: 18),
        const SectionTitle('Macro targets'),
        const Row(
          children: [
            Expanded(
              child: StatCard(
                value: '80-100g',
                label: 'Protein daily',
                color: purple,
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              child: StatCard(
                value: '20g+',
                label: 'Fibre daily',
                color: green,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Row(
          children: [
            Expanded(
              child: StatCard(value: '2.5L', label: 'Water daily', color: pink),
            ),
            SizedBox(width: 8),
            Expanded(
              child: StatCard(
                value: '1 serve',
                label: 'Vegetables',
                color: gold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const AppCard(
          child: Text(
            'Protein tips - NZ foods\n\n3 eggs = ~18g\n100g chicken breast = ~31g\n150g Anchor greek yoghurt = ~15g\n1 scoop whey = ~25g\n100g Pams cottage cheese = ~11g\n1 can Sealord tuna = ~25g\n100g beef mince = ~26g\n200g Sanitarium tofu = ~18g',
            style: TextStyle(color: muted, height: 1.55),
          ),
        ),
        const SizedBox(height: 8),
        const AppCard(
          child: Text(
            'Fibre tips - NZ foods\n\n2 Weet-Bix = ~3.3g\n1/2 cup rolled oats = ~4g\n1 tbsp chia seeds = ~5g\n1 pear = ~5g\n1 apple with skin = ~4g\n1 cup raspberries = ~8g\n1/2 cup lentils = ~8g\n1/2 cup chickpeas = ~6g\n1 medium kumara with skin = ~4g\n1 high-fibre wrap = ~6-10g\n1 cup broccoli = ~5g\n1 tbsp ground linseed = ~2g',
            style: TextStyle(color: muted, height: 1.55),
          ),
        ),
      ],
    );
  }

  List<Widget> _mobilityBoardRows() {
    final sorted = [...profiles]
      ..sort(
        (a, b) => _mobilityMinutesFor(
          '${b['id']}',
        ).compareTo(_mobilityMinutesFor('${a['id']}')),
      );
    return [
      for (var i = 0; i < sorted.length; i++)
        Builder(
          builder: (context) {
            final minutes = _mobilityMinutesFor('${sorted[i]['id']}');
            final pct = min(1.0, minutes / mobilityGoalMinutes);
            return BoardTile(
              rank: i + 1,
              initials: _initials(sorted[i]['full_name']),
              name: '${sorted[i]['full_name']}',
              detail:
                  '${_minutesLabel(minutes)} / ${_minutesLabel(mobilityGoalMinutes)}',
              score: '${(pct * 100).round()}%',
              positive: pct >= 1,
              progress: pct,
            );
          },
        ),
    ];
  }

  String _minutesLabel(num minutes) {
    final total = minutes.round();
    if (total < 60) return '$total min';
    final hours = total ~/ 60;
    final remainder = total % 60;
    return remainder == 0 ? '${hours}h' : '${hours}h ${remainder}m';
  }

  Widget _feedPage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Squad feed'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final filter in const {
                'all': 'All',
                'general': 'Posts',
                'steps': 'Steps',
                'weekly': 'Weekly',
                'mobility': 'Mobility',
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(filter.value),
                    selected: feedFilter == filter.key,
                    onSelected: (_) {
                      setState(() => feedFilter = filter.key);
                      _loadFeed();
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            children: [
              TextField(
                controller: feedCaption,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(
                  hintText:
                      'Share a meal, recipe, win, struggle, or cheeky update...',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: feedRecipe,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  hintText: 'Recipe link, optional',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickFeedPhoto,
                    icon: const Icon(Icons.photo_outlined),
                    label: const Text('Add photo'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      selectedFeedPhoto?.name ?? '',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              PrimaryButton(label: 'Post to feed', onPressed: _createFeedPost),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (feedPosts.isEmpty)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Center(
              child: Text(
                'No posts today yet.',
                style: TextStyle(color: muted),
              ),
            ),
          )
        else
          for (final post in feedPosts) _feedPost(post),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => _loadFeed(loadMore: true),
            child: const Text('Load more'),
          ),
        ),
      ],
    );
  }

  Widget _feedPost(Map<String, dynamic> post) {
    final postId = '${post['id']}';
    final mine = post['user_id'] == widget.user.id;
    final reactionRows = reactions[postId] ?? [];
    final heartRows = reactionRows
        .where((row) => row['emoji'] == '❤️')
        .toList();
    final eggplantRows = reactionRows
        .where((row) => row['emoji'] == '🍆')
        .toList();
    final createdAt = DateTime.tryParse('${post['created_at']}');
    commentControllers.putIfAbsent(postId, () => TextEditingController());
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${post['full_name'] ?? 'Member'}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (createdAt != null)
                        Text(
                          DateFormat(
                            'd MMM, h:mm a',
                            'en_NZ',
                          ).format(createdAt),
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                    ],
                  ),
                ),
                Tag('${post['type'] ?? 'post'}'),
                if (!mine) ...[
                  const SizedBox(width: 4),
                  _contentSafetyMenu(
                    contentType: 'feed_post',
                    contentId: postId,
                    userId: '${post['user_id']}',
                    memberName: '${post['full_name'] ?? 'Member'}',
                  ),
                ],
              ],
            ),
            if ((post['caption'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('${post['caption']}', style: const TextStyle(height: 1.45)),
            ],
            if ((post['image_url'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network('${post['image_url']}', fit: BoxFit.cover),
              ),
            ],
            if ((post['recipe_url'] ?? '').toString().isNotEmpty)
              TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse('${post['recipe_url']}'),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Open recipe'),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: Text('❤️ ${heartRows.length}'),
                  onPressed: () => _reactToPost(postId, '❤️'),
                ),
                ActionChip(
                  label: Text('🍆 ${eggplantRows.length}'),
                  onPressed: () => _reactToPost(postId, '🍆'),
                ),
              ],
            ),
            if (heartRows.isNotEmpty || eggplantRows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  [
                    if (heartRows.isNotEmpty)
                      '❤️ ${heartRows.map((r) => r['full_name']).join(', ')}',
                    if (eggplantRows.isNotEmpty)
                      '🍆 ${eggplantRows.map((r) => r['full_name']).join(', ')}',
                  ].join('\n'),
                  style: const TextStyle(
                    color: muted,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            for (final c in comments[postId] ?? [])
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: border)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${c['full_name']}: ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            TextSpan(text: '${c['comment']}'),
                          ],
                        ),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    if (c['user_id'] != widget.user.id)
                      _contentSafetyMenu(
                        contentType: 'feed_comment',
                        contentId: '${c['id']}',
                        userId: '${c['user_id']}',
                        memberName: '${c['full_name'] ?? 'Member'}',
                      ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: commentControllers[postId],
                    decoration: const InputDecoration(
                      hintText: 'Comment...',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _addComment(postId),
                  icon: const Icon(Icons.send_rounded, color: purple),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chatPage() {
    final typers = typingMembers.values
        .map((value) => '${value['name']}'.split(' ').first)
        .toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: SectionTitle('Squad chat'),
          ),
          Expanded(
            child: chatMessages.isEmpty
                ? const Center(
                    child: Text(
                      'No chat messages yet.',
                      style: TextStyle(color: muted),
                    ),
                  )
                : ListView.builder(
                    controller: chatScroll,
                    padding: const EdgeInsets.only(top: 4, bottom: 8),
                    itemCount: chatMessages.length,
                    itemBuilder: (_, index) =>
                        _chatMessage(chatMessages[index]),
                  ),
          ),
          if (typers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: _TypingIndicator(names: typers),
            ),
          if (replyingTo != null) _replyComposerPreview(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: chatInput,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  onChanged: _onChatChanged,
                  decoration: const InputDecoration(
                    hintText: 'Message the squad...',
                    fillColor: Colors.white,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox.square(
                dimension: 46,
                child: IconButton.filled(
                  tooltip: 'Send message',
                  onPressed: _sendChatMessage,
                  icon: const Icon(Icons.send_rounded),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _replyComposerPreview() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: BoxDecoration(
        color: purplePale,
        borderRadius: BorderRadius.circular(8),
        border: const Border(left: BorderSide(color: purple, width: 3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Replying to ${replyingTo!['full_name'] ?? 'Member'}',
                  style: const TextStyle(
                    color: purple,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                Text(
                  '${replyingTo!['message']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Cancel reply',
            onPressed: () => setState(() => replyingTo = null),
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _chatMessage(Map<String, dynamic> message) {
    final messageId = '${message['id']}';
    final mine = message['user_id'] == widget.user.id;
    final createdAt = DateTime.tryParse('${message['created_at']}');
    final reactionRows = chatReactions[messageId] ?? [];
    final likes = reactionRows.where((row) => row['emoji'] == '👍').toList();
    final eggplants = reactionRows
        .where((row) => row['emoji'] == '🍆')
        .toList();

    final replied = _chatMessageById(message['reply_to_id']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (!mine)
            Padding(
              padding: const EdgeInsets.only(left: 38, bottom: 3),
              child: Text(
                '${message['full_name'] ?? 'Member'}',
                style: const TextStyle(
                  color: muted,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ),
          Row(
            mainAxisAlignment: mine
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!mine) ...[
                CircleAvatar(
                  radius: 14,
                  backgroundColor: purplePale,
                  child: Text(
                    _initials(message['full_name'] ?? 'Member'),
                    style: const TextStyle(
                      color: purple,
                      fontWeight: FontWeight.w900,
                      fontSize: 10,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 300),
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                  decoration: BoxDecoration(
                    color: mine ? purple : Colors.white,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: Radius.circular(mine ? 16 : 4),
                      bottomRight: Radius.circular(mine ? 4 : 16),
                    ),
                    border: mine ? null : Border.all(color: border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (replied != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: mine
                                ? Colors.white.withValues(alpha: 0.14)
                                : purplePale,
                            borderRadius: BorderRadius.circular(6),
                            border: Border(
                              left: BorderSide(
                                color: mine ? Colors.white70 : purple,
                                width: 3,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${replied['full_name'] ?? 'Member'}',
                                style: TextStyle(
                                  color: mine ? Colors.white70 : purple,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                              Text(
                                '${replied['message']}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: mine ? Colors.white : text,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 7),
                      ],
                      Text(
                        '${message['message']}',
                        style: TextStyle(
                          color: mine ? Colors.white : text,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.only(
              left: mine ? 0 : 34,
              right: mine ? 2 : 0,
              top: 2,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (createdAt != null)
                  Text(
                    DateFormat(
                      'EEE d MMM, h:mm a',
                      'en_NZ',
                    ).format(createdAt.toLocal()),
                    style: const TextStyle(color: muted, fontSize: 10),
                  ),
                _chatAction(
                  tooltip: 'Reply',
                  icon: Icons.reply_rounded,
                  onPressed: () => setState(() => replyingTo = message),
                ),
                _chatReaction(messageId, '👍', likes.length),
                _chatReaction(messageId, '🍆', eggplants.length),
                if (!mine)
                  _contentSafetyMenu(
                    contentType: 'chat_message',
                    contentId: messageId,
                    userId: '${message['user_id']}',
                    memberName: '${message['full_name'] ?? 'Member'}',
                  ),
                if (mine)
                  _chatAction(
                    tooltip: 'Delete message',
                    icon: Icons.delete_outline,
                    color: red,
                    onPressed: () => _deleteChatMessage(messageId),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic>? _chatMessageById(dynamic id) {
    if (id == null) return null;
    for (final message in chatMessages) {
      if ('${message['id']}' == '$id') return message;
    }
    return null;
  }

  Widget _chatAction({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    Color color = muted,
  }) {
    return SizedBox.square(
      dimension: 28,
      child: IconButton(
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        onPressed: onPressed,
        icon: Icon(icon, size: 16, color: color),
      ),
    );
  }

  Widget _chatReaction(String messageId, String emoji, int count) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _reactToChatMessage(messageId, emoji),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Text(
          count == 0 ? emoji : '$emoji $count',
          style: const TextStyle(fontSize: 12),
        ),
      ),
    );
  }

  Widget _contentSafetyMenu({
    required String contentType,
    required String contentId,
    required String userId,
    required String memberName,
  }) {
    return SizedBox.square(
      dimension: 30,
      child: PopupMenuButton<String>(
        tooltip: 'Message options',
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.more_horiz, size: 18, color: muted),
        onSelected: (value) {
          if (value == 'report') {
            _reportContent(
              contentType: contentType,
              contentId: contentId,
              reportedUserId: userId,
              memberName: memberName,
            );
          } else if (value == 'block') {
            _blockMember(userId, memberName);
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'report',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.flag_outlined),
              title: Text('Report'),
            ),
          ),
          PopupMenuItem(
            value: 'block',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.block),
              title: Text('Block member'),
            ),
          ),
        ],
      ),
    );
  }

  _ChallengeProgress _challengeProgress() {
    final totalDays = challengeEnd.difference(challengeStart).inDays + 1;
    var currentDay = DateTime.now().difference(challengeStart).inDays + 1;
    currentDay = currentDay.clamp(1, totalDays);
    return _ChallengeProgress(
      currentDay: currentDay,
      totalDays: totalDays,
      percent: ((currentDay / totalDays) * 100).round(),
    );
  }

  String _firstName() => '${profile['full_name'] ?? 'Member'}'.split(' ').first;

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour >= 17) return 'Good evening';
    if (hour >= 12) return 'Kia ora';
    return 'Morena';
  }

  int get _stepGoal {
    final goal = _num(profile['daily_step_goal']).toInt();
    return goal > 0 ? goal : configuredDefaultStepGoal;
  }

  String _formatPenalty(num missedTasks) {
    return _formatPenaltyFromAmount(missedTasks * penaltyAmount);
  }

  String _formatPenaltyFromAmount(num total) {
    final value = total == total.roundToDouble()
        ? total.toStringAsFixed(0)
        : total
              .toStringAsFixed(2)
              .replaceFirst(RegExp(r'0+$'), '')
              .replaceFirst(RegExp(r'\.$'), '');
    return penaltyUnitPosition == 'suffix'
        ? '$value $penaltyUnit'
        : '$penaltyUnit$value';
  }

  String _penaltyBoardDetail(Map<String, dynamic> member) {
    final owed = _num(member['penalty_points']) * penaltyAmount;
    final settled = _settledPenaltyFor('${member['id']}');
    final remaining = max<num>(0, owed - settled);
    return '${_formatPenaltyFromAmount(remaining)} $penaltyMemberSuffix '
        '(${_formatPenaltyFromAmount(settled)} settled)';
  }
}

int _positiveInt(dynamic value, int fallback) {
  final parsed = value is num ? value.toInt() : int.tryParse('$value');
  return parsed != null && parsed > 0 ? parsed : fallback;
}

double _positiveDouble(dynamic value, double fallback) {
  final parsed = value is num ? value.toDouble() : double.tryParse('$value');
  return parsed != null && parsed > 0 ? parsed : fallback;
}

int _boundedInt(dynamic value, int fallback, int minimum, int maximum) {
  final parsed = value is num ? value.toInt() : int.tryParse('$value');
  if (parsed == null || parsed < minimum || parsed > maximum) return fallback;
  return parsed;
}

String _nonEmptyString(dynamic value, String fallback) {
  final parsed = value?.toString().trim() ?? '';
  return parsed.isEmpty ? fallback : parsed;
}

List<DailyTask> _configuredTasks(dynamic value) {
  if (value is! List) return List.of(defaultDailyTasks);
  final defaultsById = {for (final task in defaultDailyTasks) task.id: task};
  final configured = <DailyTask>[];

  for (final item in value) {
    if (item is! Map) continue;
    final id = '${item['id'] ?? ''}';
    final fallback = defaultsById[id];
    if (fallback == null || item['enabled'] == false) continue;
    configured.add(
      DailyTask(
        id: id,
        name: _nonEmptyString(item['name'], fallback.name),
        note: _nonEmptyString(item['note'], fallback.note),
        needsPhoto: item['needs_photo'] is bool
            ? item['needs_photo'] as bool
            : fallback.needsPhoto,
      ),
    );
  }

  return configured.isEmpty ? List.of(defaultDailyTasks) : configured;
}

class MobilityPlayerDialog extends StatefulWidget {
  const MobilityPlayerDialog({
    required this.title,
    required this.videoId,
    required this.durationMinutes,
    required this.onSave,
    super.key,
  });

  final String title;
  final String videoId;
  final int durationMinutes;
  final Future<void> Function(int watchedSeconds, bool completed) onSave;

  @override
  State<MobilityPlayerDialog> createState() => _MobilityPlayerDialogState();
}

class _MobilityPlayerDialogState extends State<MobilityPlayerDialog>
    with WidgetsBindingObserver {
  late final YoutubePlayerController controller;
  Timer? timer;
  double furthestSequentialSecond = 0;
  double accumulatedWatchSeconds = 0;
  DateTime? lastWatchTick;
  bool playing = false;
  bool saving = false;
  bool completionReached = false;
  String status = 'Press play when you are ready.';

  double get requiredSeconds => widget.durationMinutes * 60 * 0.9;
  double get progress => min(1, accumulatedWatchSeconds / requiredSeconds);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: false,
      params: const YoutubePlayerParams(
        showControls: false,
        enableKeyboard: false,
        showFullscreenButton: false,
        pointerEvents: PointerEvents.none,
        playsInline: true,
      ),
    );
    timer = Timer.periodic(const Duration(seconds: 1), (_) => _checkPlayback());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      controller.pauseVideo();
      if (mounted) {
        setState(() {
          playing = false;
          lastWatchTick = null;
          status = 'Paused while the app is in the background.';
        });
      }
    }
  }

  Future<void> _checkPlayback() async {
    if (!mounted || saving) return;
    if (playing) {
      final now = DateTime.now();
      if (lastWatchTick != null) {
        final elapsed = now.difference(lastWatchTick!).inMilliseconds / 1000;
        if (elapsed > 0 && elapsed < 3) {
          accumulatedWatchSeconds += elapsed;
        }
      }
      lastWatchTick = now;

      if (accumulatedWatchSeconds >= requiredSeconds && !completionReached) {
        await controller.pauseVideo();
        if (!mounted) return;
        setState(() {
          completionReached = true;
          playing = false;
          lastWatchTick = null;
          status = 'Session complete. Save your mobility time below.';
        });
        return;
      }

      setState(() {
        status = 'Keep moving - your watched time is counting.';
      });
    }

    // The iOS YouTube WebView can report an unknown or buffering state while
    // video is visibly playing. Our Play/Pause button drives the watch clock.
    try {
      final state = await controller.playerState;
      final position = await controller.currentTime;
      final rate = await controller.playbackRate;
      if (!mounted) return;

      if (rate > 1.01) {
        await controller.setPlaybackRate(1);
        setState(() => status = 'Playback speed reset to normal.');
        return;
      }

      if (playing && position > 0) {
        if (position > furthestSequentialSecond + 3) {
          await controller.pauseVideo();
          await controller.seekTo(seconds: furthestSequentialSecond);
          setState(() {
            playing = false;
            lastWatchTick = null;
            status = 'Forward skipping is not counted. Continue from here.';
          });
          return;
        }
        if (position >= furthestSequentialSecond - 1.5) {
          furthestSequentialSecond = max(furthestSequentialSecond, position);
        }
      }

      if (state == PlayerState.ended) {
        setState(() {
          completionReached = accumulatedWatchSeconds >= requiredSeconds;
          playing = false;
          lastWatchTick = null;
          status = completionReached
              ? 'Session complete. Save your mobility time below.'
              : 'Video ended. Save the mobility time you watched.';
        });
      }
    } catch (_) {
      // A transient JavaScript bridge failure must not erase watch time.
    }
  }

  Future<void> _togglePlayback() async {
    if (playing) {
      await controller.pauseVideo();
      if (mounted) {
        setState(() {
          playing = false;
          lastWatchTick = null;
        });
      }
    } else {
      await controller.playVideo();
      if (mounted) {
        setState(() {
          playing = true;
          lastWatchTick = DateTime.now();
        });
      }
    }
  }

  Future<void> _saveAndClose() async {
    if (saving) return;
    if (accumulatedWatchSeconds < 55) {
      setState(() => status = 'Watch at least one minute before saving.');
      return;
    }
    setState(() {
      saving = true;
      playing = false;
      status = 'Saving your mobility minutes...';
    });
    await controller.pauseVideo();
    try {
      await widget.onSave(
        accumulatedWatchSeconds.round(),
        completionReached || accumulatedWatchSeconds >= requiredSeconds,
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        saving = false;
        status = _friendlyError(error);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final watchedMinutes = (accumulatedWatchSeconds / 60).floor();
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: YoutubePlayer(
                controller: controller,
                aspectRatio: 16 / 9,
                autoFullScreen: false,
                enableFullScreenOnVerticalDrag: false,
              ),
            ),
            const SizedBox(height: 14),
            ProgressLabel(
              label: 'Sequential watch time',
              value: '$watchedMinutes / ${widget.durationMinutes} min',
            ),
            LinearProgress(value: progress),
            const SizedBox(height: 8),
            Text(status, style: const TextStyle(color: muted, fontSize: 12)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Discard & close'),
        ),
        FilledButton.icon(
          onPressed: saving || completionReached ? null : _togglePlayback,
          icon: Icon(playing ? Icons.pause : Icons.play_arrow),
          label: Text(playing ? 'Pause' : 'Play'),
        ),
        FilledButton.icon(
          onPressed: saving ? null : _saveAndClose,
          icon: const Icon(Icons.save_outlined),
          label: Text(saving ? 'Saving...' : 'Save time & close'),
        ),
      ],
    );
  }
}

String? _youtubeVideoId(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null) return null;
  if (uri.host.contains('youtu.be')) {
    return uri.pathSegments.isEmpty ? null : uri.pathSegments.first;
  }
  if (uri.host.contains('youtube.com')) {
    final queryId = uri.queryParameters['v'];
    if (queryId != null && queryId.isNotEmpty) return queryId;
    final marker = uri.pathSegments.indexWhere(
      (segment) => segment == 'embed' || segment == 'shorts',
    );
    if (marker >= 0 && marker + 1 < uri.pathSegments.length) {
      return uri.pathSegments[marker + 1];
    }
  }
  return RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(value.trim())
      ? value.trim()
      : null;
}

class _TypingIndicator extends StatefulWidget {
  const _TypingIndicator({required this.names});

  final List<String> names;

  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.names.length == 1
        ? '${widget.names.first} is typing'
        : '${widget.names.take(2).join(' and ')} are typing';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(color: muted, fontSize: 11)),
        const SizedBox(width: 5),
        AnimatedBuilder(
          animation: _controller,
          builder: (_, _) {
            final active = (_controller.value * 3).floor() % 3;
            return Row(
              children: List.generate(
                3,
                (index) => Container(
                  width: 4,
                  height: 4,
                  margin: const EdgeInsets.only(right: 3),
                  decoration: BoxDecoration(
                    color: muted.withValues(alpha: index <= active ? 1 : 0.3),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ChallengeProgress {
  const _ChallengeProgress({
    required this.currentDay,
    required this.totalDays,
    required this.percent,
  });

  final int currentDay;
  final int totalDays;
  final int percent;
}

class _Header extends StatelessWidget {
  const _Header({required this.progress});

  final _ChallengeProgress progress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        children: [
          const BrandHeader(subtitle: 'Bitches Be Skinny Not Inflamed'),
          const SizedBox(height: 8),
          Text(
            'Day ${progress.currentDay} of ${progress.totalDays}',
            style: const TextStyle(
              color: purple,
              fontSize: 22,
              fontWeight: FontWeight.w900,
              letterSpacing: 1,
            ),
          ),
          Text(
            prettyDate.format(DateTime.now()),
            style: const TextStyle(color: muted, fontSize: 13),
          ),
          const SizedBox(height: 8),
          LinearProgress(value: progress.percent / 100),
        ],
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({
    required this.tab,
    required this.feedHasNew,
    required this.onTap,
    required this.onAccount,
  });

  final int tab;
  final bool feedHasNew;
  final ValueChanged<int> onTap;
  final VoidCallback onAccount;

  @override
  Widget build(BuildContext context) {
    final labels = ['My Day', 'Squad', 'Mobility', 'Feed', 'Chat'];
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => onTap(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: tab == i ? purple : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        labels[i].toUpperCase(),
                        style: TextStyle(
                          color: tab == i ? purple : muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: .5,
                        ),
                      ),
                      if (i == 3 && feedHasNew)
                        const Positioned(
                          right: 14,
                          top: 0,
                          child: CircleAvatar(radius: 4, backgroundColor: pink),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          SizedBox(
            width: 50,
            child: IconButton(
              tooltip: 'Account and safety',
              onPressed: onAccount,
              icon: const Icon(
                Icons.manage_accounts_outlined,
                size: 20,
                color: muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BrandHeader extends StatelessWidget {
  const BrandHeader({required this.subtitle, super.key});

  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text(
          'BBSNI',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: purple,
            fontWeight: FontWeight.w900,
            fontSize: 36,
            height: 1,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: muted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: .5,
          ),
        ),
      ],
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color = Colors.white,
    this.borderColor = border,
    super.key,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: purple,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
    );
  }
}

class StatusMessage extends StatelessWidget {
  const StatusMessage({
    required this.message,
    required this.isError,
    super.key,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFCEBEB) : const Color(0xFFE1F5EE),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: isError ? const Color(0xFFA32D2D) : const Color(0xFF0F6E56),
          fontSize: 13,
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.textValue, {super.key});

  final String textValue;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        textValue.toUpperCase(),
        style: const TextStyle(
          color: muted,
          fontSize: 13,
          fontWeight: FontWeight.w900,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

class StatCard extends StatelessWidget {
  const StatCard({
    required this.value,
    required this.label,
    required this.color,
    super.key,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Column(
        children: [
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontSize: 28,
              fontWeight: FontWeight.w900,
              height: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label.toUpperCase(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: muted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class ProgressRing extends StatelessWidget {
  const ProgressRing({required this.done, super.key});

  final int done;

  @override
  Widget build(BuildContext context) {
    final pct = done / totalTasks;
    return SizedBox(
      width: 118,
      height: 118,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 110,
            height: 110,
            child: CircularProgressIndicator(
              value: pct,
              strokeWidth: 10,
              backgroundColor: const Color(0xFFEEEEEE),
              valueColor: const AlwaysStoppedAnimation(pink),
              strokeCap: StrokeCap.round,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${(pct * 100).round()}%',
                style: const TextStyle(
                  color: purple,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
              Text(
                '$done of $totalTasks',
                style: const TextStyle(
                  color: muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class LinearProgress extends StatelessWidget {
  const LinearProgress({required this.value, super.key});

  final double value;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: LinearProgressIndicator(
        minHeight: 7,
        value: value.clamp(0, 1),
        backgroundColor: const Color(0xFFEEEEEE),
        valueColor: const AlwaysStoppedAnimation(pink),
      ),
    );
  }
}

class ProgressLabel extends StatelessWidget {
  const ProgressLabel({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ),
          Text(value, style: const TextStyle(color: muted, fontSize: 12)),
        ],
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {this.valueColor, super.key});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: muted, fontSize: 13),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? text,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class SmallButton extends StatelessWidget {
  const SmallButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: purplePale,
        foregroundColor: purple,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) Icon(icon, size: 16),
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
          ),
          if (trailingIcon != null) Icon(trailingIcon, size: 16),
        ],
      ),
    );
  }
}

class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    required this.icon,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 30,
      height: 30,
      child: IconButton.filled(
        padding: EdgeInsets.zero,
        iconSize: 18,
        style: IconButton.styleFrom(
          backgroundColor: purple,
          foregroundColor: Colors.white,
        ),
        onPressed: onPressed,
        icon: Icon(icon),
      ),
    );
  }
}

class MiniAction extends StatelessWidget {
  const MiniAction({required this.label, required this.onPressed, super.key});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: purplePale,
          foregroundColor: purple,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
        ),
      ),
    );
  }
}

class BoardTile extends StatelessWidget {
  const BoardTile({
    required this.initials,
    required this.name,
    required this.detail,
    required this.score,
    this.rank,
    this.top = false,
    this.positive = false,
    this.danger = false,
    this.progress,
    super.key,
  });

  final int? rank;
  final String initials;
  final String name;
  final String detail;
  final String score;
  final bool top;
  final bool positive;
  final bool danger;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        color: danger
            ? const Color(0xFFFCEBEB)
            : top
            ? const Color(0xFFFAEEDA)
            : Colors.white,
        borderColor: danger
            ? const Color(0xFFF7C1C1)
            : top
            ? gold
            : border,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            if (rank != null)
              SizedBox(
                width: 24,
                child: Text(
                  '$rank',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: top ? gold : muted,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            if (rank != null) const SizedBox(width: 8),
            CircleAvatar(
              radius: 17,
              backgroundColor: purplePale,
              child: Text(
                initials,
                style: const TextStyle(
                  color: purple,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    detail,
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                  if (progress != null) ...[
                    const SizedBox(height: 6),
                    LinearProgress(value: progress!),
                  ],
                ],
              ),
            ),
            Text(
              score,
              style: TextStyle(
                color: danger
                    ? red
                    : positive
                    ? green
                    : text,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: purplePale,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          color: purple,
          fontSize: 11,
          fontWeight: FontWeight.w900,
          letterSpacing: .4,
        ),
      ),
    );
  }
}

List<Map<String, dynamic>> _rows(dynamic rows) {
  return (rows as List)
      .map((row) => Map<String, dynamic>.from(row as Map))
      .toList();
}

num _num(dynamic value) {
  if (value is num) return value;
  if (value == null) return 0;
  return num.tryParse('$value') ?? 0;
}

int _countTasks(Map<String, dynamic>? log) {
  if (log == null) return 0;
  return dailyTasks.where((task) => log['${task.id}_done'] == true).length;
}

String _initials(dynamic name) {
  final parts = '$name'
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'M';
  return parts
      .map((part) => part[0])
      .join()
      .substring(0, min(2, parts.length))
      .toUpperCase();
}

DateTime _dateOrLate(dynamic value) {
  if (value == null) return DateTime(9999, 12, 31);
  return DateTime.tryParse('$value') ?? DateTime(9999, 12, 31);
}

String _friendlyError(Object error) {
  final text = error.toString();
  return text
      .replaceFirst('Exception: ', '')
      .replaceFirst('PostgrestException(message: ', '')
      .trim();
}

String _formatInt(num value) {
  return NumberFormat.decimalPattern('en_NZ').format(value.round());
}
