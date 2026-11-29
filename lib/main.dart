import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';
import 'insights_report.dart';
import 'theme.dart';
import 'voice.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      title: 'Kirana Saathi · Your shop, understood',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      home: const KiranaApp(),
    ),
  );
}

const languages = <String, String>{
  'en': 'English',
  'hi': 'हिन्दी',
  'bn': 'বাংলা',
  'ta': 'தமிழ்',
  'te': 'తెలుగు',
  'mr': 'मराठी',
  'gu': 'ગુજરાતી',
  'kn': 'ಕನ್ನಡ',
  'ml': 'മലയാളം',
  'pa': 'ਪੰਜਾਬੀ',
  'ur': 'اردو',
  'or': 'ଓଡ଼ିଆ',
  'as': 'অসমীয়া',
  'ne': 'नेपाली',
  'sd': 'سنڌي',
  'sa': 'संस्कृतम्',
  'ks': 'کٲشُر',
};
const languageNames = [
  'English',
  'Hindi',
  'Bengali',
  'Tamil',
  'Telugu',
  'Marathi',
  'Gujarati',
  'Kannada',
  'Malayalam',
  'Punjabi',
  'Urdu',
  'Odia',
  'Assamese',
  'Nepali',
  'Sindhi',
  'Sanskrit',
  'Kashmiri',
];
const eventLabels = {
  'sale': 'Purchase',
  'request': 'Product enquiry',
  'stockout': 'Unavailable',
  'praise': 'Appreciation',
  'price_objection': 'Price concern',
  'other': 'Other / cancelled',
};
const eventColors = {
  'sale': green,
  'request': Color(0xFF6482A7),
  'stockout': Color(0xFFC27D39),
  'praise': Color(0xFF8B79A7),
  'price_objection': Color(0xFFBA7466),
  'other': muted,
};

class KiranaApp extends StatefulWidget {
  const KiranaApp({super.key});
  @override
  State<KiranaApp> createState() => _KiranaAppState();
}

class _KiranaAppState extends State<KiranaApp> {
  final prefs = SharedPreferencesAsync();
  final voice = ShopVoice();
  final dictationVoice = ShopVoice();
  final setupController = TextEditingController();
  VoidCallback? dictationChanged;
  String translatedSummary = '';
  String translatedSource = '';
  String translatedLanguage = '';
  ReportTimeline reportTimeline = ReportTimeline.daily;
  bool reportAllDates = true;
  DateTime reportAnchor = calendarDay(DateTime.now());
  DateTime reportStart = calendarDay(DateTime.now());
  DateTime reportEnd = calendarDay(DateTime.now());
  InsightsReport get insightsReport {
    final dates = reportAllDates
        ? recordedReportDates(conversations, fallback: reportAnchor)
        : (start: reportStart, end: reportEnd);
    return InsightsReport(
      conversations: conversations,
      observations: events,
      start: dates.start,
      end: dates.end,
      timeline: reportTimeline,
    );
  }

  bool get summaryTranslated =>
      translatedSource == summary &&
      translatedLanguage == language &&
      translatedSummary.isNotEmpty;
  String get displaySummary => summaryTranslated ? translatedSummary : summary;
  ShopApi? api;
  Map<String, dynamic> state = {};
  Map<String, dynamic> health = {};
  bool get voiceAvailable =>
      health['transcription'] == true || health['ai'] == true;
  bool ready = false, busy = false, sample = false, listening = false;
  int stage = 0, page = 0;
  String language = 'en', error = '', search = '', filter = 'all';
  Timer? poll;
  bool polling = false;
  bool playingAudio = false;
  Timer? playbackPoll;
  String customerFilter = '';
  Map<String, dynamic> draft = {};
  List<Map<String, dynamic>> get events =>
      List<Map<String, dynamic>>.from(state['events'] ?? []);
  List<Map<String, dynamic>> get conversations =>
      List<Map<String, dynamic>>.from(state['conversations'] ?? []);
  List<Map<String, dynamic>> get products =>
      List<Map<String, dynamic>>.from(state['products'] ?? []);
  Map<String, dynamic> get profile =>
      Map<String, dynamic>.from(state['profile'] ?? {});
  Map<String, dynamic> get stats =>
      Map<String, dynamic>.from(state['stats'] ?? {});
  bool get hindi => language == 'hi';
  String tr(String en, String hi) => hindi ? hi : en;
  @override
  void initState() {
    super.initState();
    initialize();
  }

  Future<void> initialize() async {
    final token = await prefs.getString('shop_token') ?? const Uuid().v4();
    await prefs.setString('shop_token', token);
    final launch = await voice.launchOptions();
    final launchServer = launch['server'] as String?;
    if (launchServer != null &&
        ['http', 'https'].contains(Uri.tryParse(launchServer)?.scheme)) {
      await prefs.setString('server', launchServer);
    }
    // The web app and its API are hosted together. Ignore stale phone-server
    // preferences when opening a newly deployed browser release.
    api = ShopApi(
      token,
      base: kIsWeb ? Uri.base.origin : await prefs.getString('server'),
    );
    language = await prefs.getString('language') ?? 'en';
    sample = await prefs.getBool('sample') ?? false;
    try {
      health = await api!.get('/api/health');
      state = await api!.get('/api/state');
      if (profile.isNotEmpty) {
        stage = 2;
      }
    } catch (e) {
      error = cleanError(e);
    }
    if (mounted) {
      setState(() {
        ready = true;
      });
    }
    if (launch['demo'] == true && mounted) {
      await openSample();
    }
    poll = Timer.periodic(const Duration(seconds: 6), (_) async {
      if (stage != 2 || busy || polling) {
        return;
      }
      polling = true;
      final polledApi = api;
      const offlineMessage =
          'Shop server disconnected. Showing the last loaded insights.';
      try {
        final status = await voice.status();
        if (mounted) {
          setState(() {
            listening = status['active'] == true;
            if ((status['error'] ?? '').toString().isNotEmpty) {
              error = status['error'];
            }
          });
        }
        final data = await polledApi!.get('/api/state');
        if (mounted) {
          setState(() {
            if (identical(api, polledApi) && stage == 2) {
              state = data;
            }
            if (error == offlineMessage) {
              error = '';
            }
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            error = offlineMessage;
          });
        }
      } finally {
        polling = false;
      }
    });
  }

  String cleanError(Object e) => e.toString().replaceFirst('Exception: ', '');
  Future<void> perform(Future<void> Function() task) async {
    if (busy) {
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await task();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = cleanError(e);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Future<void> refresh() async {
    final s = await api!.get('/api/state');
    if (mounted) {
      setState(() {
        state = s;
      });
    }
  }

  Future<void> openSample() async => perform(() async {
    await voice.stop();
    await stopAudio();
    listening = false;
    final savedToken = sample
        ? api!.token
        : await prefs.getString('sample_token');
    final token = savedToken ?? const Uuid().v4();
    final target = ShopApi(token, base: api!.base);
    // Seed only on the first visit. Returning must preserve even an empty demo.
    final nextState = savedToken == null
        ? await target.post('/api/demo', {})
        : await target.get('/api/state');
    if (!sample) {
      await prefs.setString('real_token', api!.token);
    }
    await prefs.setString('sample_token', token);
    await prefs.setString('shop_token', token);
    api = target;
    state = nextState;
    sample = true;
    stage = 2;
    page = 0;
    customerFilter = '';
    await prefs.setBool('sample', true);
    await prefs.setString('language', language);
  });
  Future<void> chooseLanguage() async {
    await prefs.setString('language', language);
    setState(() {
      stage = 1;
    });
  }

  Future<bool> checkVoiceConnection() async {
    try {
      final latest = await api!.get('/api/health');
      if (!mounted) return false;
      setState(() {
        health = latest;
      });
      if (!voiceAvailable) {
        throw Exception(
          'Gemini voice needs GEMINI_API_KEY on ${api!.base}. Add the key and recreate the server container.',
        );
      }
      return true;
    } catch (e) {
      if (mounted) {
        setState(() {
          error = cleanError(e);
        });
      }
      return false;
    }
  }

  Future<void> toggleListening() async {
    if (listening) {
      await perform(() async {
        await voice.stop();
        listening = false;
        await refresh();
      });
      return;
    }
    if (!await checkVoiceConnection()) return;
    if (!mounted) return;
    final consent = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Ready to listen?', 'सुनना शुरू करें?')),
        content: Text(
          'Let people in your shop know that conversations are being recorded and analyzed. Pause for private conversations. Audio is sent to Gemini for transcription; the app does not retain raw audio after processing. Transcripts stay until you delete them. Android shows an ongoing recording notification.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('People are informed · Start'),
          ),
        ],
      ),
    );
    if (consent != true || !mounted) {
      return;
    }
    await perform(() async {
      await voice.start(
        api!,
        language,
        'shop',
        (_) {
          refresh();
        },
        (message) {
          if (mounted) {
            setState(() {
              error = message;
            });
          }
        },
      );
      listening = true;
    });
  }

  @override
  void dispose() {
    poll?.cancel();
    playbackPoll?.cancel();
    voice.dispose();
    dictationVoice.dispose();
    setupController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) => Scaffold(
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : stage < 2
          ? onboarding()
          : dashboard(),
      bottomNavigationBar: stage == 2 && MediaQuery.sizeOf(context).width < 900
          ? NavigationBar(
              selectedIndex: page > 3 ? 0 : page,
              onDestinationSelected: (i) => setState(() {
                page = i;
              }),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.grid_view_rounded),
                  label: tr('Overview', 'आज'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.forum_outlined),
                  label: tr('Conversations', 'बातचीत'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: tr('Products', 'सामान'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: tr('Insights', 'सुझाव'),
                ),
              ],
            )
          : null,
    ),
  );

  Widget errorBanner() => error.isEmpty
      ? const SizedBox.shrink()
      : Container(
          margin: const EdgeInsets.only(bottom: 18),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1E4),
            border: Border.all(color: const Color(0xFFEFD6BA)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline,
                color: Color(0xFF9C6333),
                size: 19,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  error,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF81552F),
                  ),
                ),
              ),
              IconButton(
                onPressed: () => setState(() {
                  error = '';
                }),
                icon: const Icon(Icons.close, size: 16),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        );

  Future<void> playText(String text, {String locale = 'en'}) =>
      perform(() => startPlayback(text, locale));

  Future<void> startPlayback(String text, String locale) async {
    await voice.speak(text, locale);
    playingAudio = true;
    playbackPoll?.cancel();
    var ticks = 0;
    playbackPoll = Timer.periodic(const Duration(milliseconds: 700), (
      timer,
    ) async {
      ticks++;
      try {
        if (ticks > 2 && !await voice.isSpeaking()) {
          timer.cancel();
          if (mounted) {
            setState(() {
              playingAudio = false;
            });
          }
        }
      } catch (_) {
        timer.cancel();
        if (mounted) {
          setState(() {
            playingAudio = false;
          });
        }
      }
    });
  }

  Future<void> stopAudio() async {
    playbackPoll?.cancel();
    await voice.stopSpeaking();
    if (mounted) {
      setState(() {
        playingAudio = false;
      });
    }
  }

  Widget playButton(String text, String label, {String locale = 'en'}) =>
      OutlinedButton.icon(
        onPressed: busy ? null : () => playText(text, locale: locale),
        icon: const Icon(Icons.play_circle_outline, size: 18),
        label: Text(label),
      );
  Widget stopAudioButton() => OutlinedButton.icon(
    onPressed: stopAudio,
    icon: const Icon(Icons.stop_circle_outlined, size: 18),
    label: const Text('Stop audio'),
  );
  List<Map<String, dynamic>> get demoCustomers =>
      List<Map<String, dynamic>>.from(state['demo_customers'] ?? []);

  Widget onboarding() => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: ListView(
          padding: const EdgeInsets.all(28),
          children: [
            Row(
              children: [
                const Brand(),
                const Spacer(),
                TextButton.icon(
                  onPressed: connectionDialog,
                  icon: const Icon(Icons.settings_outlined, size: 17),
                  label: const Text('Connection'),
                ),
              ],
            ),
            const SizedBox(height: 50),
            errorBanner(),
            Row(
              children: [
                Tag(
                  stage == 0
                      ? '01 / 02 · YOUR LANGUAGE'
                      : '02 / 02 · YOUR BUSINESS',
                ),
                const Spacer(),
                const Tag('MADE FOR YOUR DUKAAN', color: muted),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              stage == 0
                  ? 'Your shop speaks.\nLet’s understand it.'
                  : tr(
                      'Tell us about\nyour shop.',
                      'अपनी दुकान के\nबारे में बताइए।',
                    ),
              style: const TextStyle(
                fontSize: 42,
                height: 1.15,
                letterSpacing: -1.8,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              stage == 0
                  ? 'Choose the language you speak at your counter.\nA little conversation can tell you a lot about your business.'
                  : tr(
                      'Speak naturally. What do you sell, who visits, and what would you like to improve?',
                      'आप क्या बेचते हैं, कौन आता है, और आप क्या सुधारना चाहते हैं?',
                    ),
              style: const TextStyle(color: muted, fontSize: 15),
            ),
            const SizedBox(height: 30),
            if (stage == 0) languagePicker() else setupPanel(),
            const SizedBox(height: 24),
            if (stage == 0)
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: busy ? null : chooseLanguage,
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: const Text('Continue'),
                  ),
                  const SizedBox(width: 14),
                  TextButton(
                    onPressed: busy ? null : openSample,
                    child: const Text('Explore a sample shop →'),
                  ),
                ],
              )
            else
              TextButton.icon(
                onPressed: () => setState(() {
                  stage = 0;
                }),
                icon: const Icon(Icons.arrow_back, size: 16),
                label: const Text('Change language'),
              ),
            const SizedBox(height: 24),
            if (busy) const LinearProgressIndicator(),
            const SizedBox(height: 20),
            const Text(
              'Powered by Gemini · India Runs on Voice',
              style: TextStyle(color: muted, fontSize: 10, letterSpacing: .5),
            ),
          ],
        ),
      ),
    ),
  );

  Widget languagePicker() => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading(
          'A familiar language. A better start.',
          subtitle: 'You can change this later.',
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, c) => Wrap(
            spacing: 10,
            runSpacing: 10,
            children: languages.entries.indexed.map((entry) {
              final i = entry.$1, e = entry.$2;
              return SizedBox(
                width:
                    (c.maxWidth - (c.maxWidth > 600 ? 30 : 10)) /
                    (c.maxWidth > 600 ? 4 : 2),
                child: InkWell(
                  onTap: () => setState(() {
                    language = e.key;
                  }),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: language == e.key ? mint : cream,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: language == e.key ? green : line,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.value,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                              Text(
                                languageNames[i],
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (language == e.key)
                          const Icon(
                            Icons.check_circle,
                            size: 18,
                            color: green,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          '17 Indian language options. Availability and accuracy depend on the speech provider. Interface: English and Hindi; other choices set the transcription language.',
          style: TextStyle(fontSize: 11, color: muted),
        ),
      ],
    ),
  );

  Widget setupPanel() => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Tag(languages[language] ?? 'English', icon: Icons.translate),
            const Spacer(),
            Tag(
              voiceAvailable
                  ? 'Gemini key configured'
                  : 'Tap mic to check Gemini',
              color: voiceAvailable ? green : orange,
            ),
          ],
        ),
        const SizedBox(height: 20),
        Center(
          child: Column(
            children: [
              InkWell(
                onTap: busy ? null : recordSetup,
                borderRadius: BorderRadius.circular(40),
                child: Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    color: (voice.active || dictationVoice.active)
                        ? orange
                        : green,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    (voice.active || dictationVoice.active)
                        ? Icons.stop_rounded
                        : Icons.mic_rounded,
                    size: 34,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                (voice.active || dictationVoice.active)
                    ? tr(
                        'Recording · tap to transcribe',
                        'रिकॉर्ड हो रहा है · पूरा करने के लिए दबाएँ',
                      )
                    : tr(
                        'Tap and tell us your story',
                        'दबाएँ और अपनी दुकान के बारे में बोलें',
                      ),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                '“I run Sharma General Store in Indore. We sell milk,\natta and snacks. I want to know what customers ask for.”',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        TextFormField(
          controller: setupController,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Your shop story',
            hintText: 'Speak above with Gemini, or type your shop story here.',
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: busy || voice.active || dictationVoice.active
              ? null
              : () => perform(() async {
                  draft = await api!.post('/api/profile/parse', {
                    'text': setupController.text,
                  });
                  if (mounted) {
                    await reviewProfile();
                  }
                }),
          icon: const Icon(Icons.auto_awesome, size: 17),
          label: Text(tr('Understand my shop', 'मेरी दुकान समझें')),
        ),
        const SizedBox(height: 12),
        const Text(
          'You’ll review everything before it becomes your shop profile.',
          style: TextStyle(fontSize: 11, color: muted),
        ),
      ],
    ),
  );

  Future<void> recordSetup() async {
    if (voice.active) {
      await perform(() async {
        await voice.stop();
      });
      return;
    }
    if (!await checkVoiceConnection()) return;
    await perform(() async {
      await voice.start(
        api!,
        language,
        'setup',
        (r) {
          if (mounted) {
            setState(() {
              setupController.text += '${r['text'] ?? ''} ';
            });
          }
        },
        (e) {
          if (mounted) {
            setState(() {
              error = e;
            });
          }
        },
      );
    });
    setState(() {});
  }

  Future<void> geminiDictation(TextEditingController controller) async {
    try {
      if (dictationVoice.active) {
        await dictationVoice.stop();
      } else {
        if (listening || voice.active) {
          throw Exception(
            'Pause shop listening before recording a separate conversation.',
          );
        }
        if (!await checkVoiceConnection()) return;
        await dictationVoice.start(
          api!,
          language,
          'setup',
          (result) {
            controller.text += '${result['text'] ?? ''} ';
            if (mounted) {
              setState(() {});
            }
            dictationChanged?.call();
          },
          (message) {
            if (mounted) {
              setState(() {
                error = message;
              });
            }
            dictationChanged?.call();
          },
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = cleanError(e);
        });
      }
    }
    if (mounted) {
      setState(() {});
    }
    dictationChanged?.call();
  }

  Future<void> reviewProfile() async {
    final name = TextEditingController(text: draft['name'] ?? '');
    final owner = TextEditingController(text: draft['owner'] ?? '');
    final location = TextEditingController(text: draft['location'] ?? '');
    final items = TextEditingController(
      text: (draft['products'] as List? ?? []).join(', '),
    );
    final goals = TextEditingController(text: draft['goals'] ?? '');
    String validation = '';
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Your shop, in a few words'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Check these details. Only save what is accurate.',
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: name,
                    decoration: InputDecoration(
                      labelText: 'Shop name',
                      errorText: validation.isEmpty ? null : validation,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: owner,
                    decoration: const InputDecoration(
                      labelText: 'Owner (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: location,
                    decoration: const InputDecoration(
                      labelText: 'Location (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: items,
                    decoration: const InputDecoration(
                      labelText: 'Products, separated by commas',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: goals,
                    decoration: const InputDecoration(
                      labelText: 'What would you like to improve?',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep editing'),
            ),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty) {
                  update(() {
                    validation = 'Please enter a shop name';
                  });
                } else {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Set up my shop'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await api!.post('/api/profile', {
        ...draft,
        'name': name.text.trim(),
        'owner': owner.text.trim(),
        'location': location.text.trim(),
        'products': items.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
        'goals': goals.text.trim(),
      });
      if (stage < 2) {
        sample = false;
        await prefs.setBool('sample', false);
      }
      await refresh();
      stage = 2;
    }
    for (final c in [name, owner, location, items, goals]) {
      c.dispose();
    }
  }

  Widget dashboard() => LayoutBuilder(
    builder: (context, constraints) {
      final desktop = constraints.maxWidth >= 900;
      return Row(
        children: [
          if (desktop) sidebar(),
          Expanded(
            child: Column(
              children: [
                topbar(desktop),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(desktop ? 30 : 18),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1440),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          errorBanner(),
                          if (busy)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 12),
                              child: LinearProgressIndicator(minHeight: 2),
                            ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 18),
                            child: Row(
                              children: [
                                Tag(
                                  sample ? 'SAMPLE SHOP' : 'YOUR SHOP',
                                  color: sample ? orange : green,
                                  icon: sample
                                      ? Icons.science_outlined
                                      : Icons.storefront_outlined,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    sample
                                        ? 'Illustrative conversations · No real sales data'
                                        : 'Your shop and demo data stay separate',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: muted,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : sample
                                      ? startOwnShop
                                      : openSample,
                                  child: Text(
                                    sample ? 'Your shop' : 'Demo shop',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          switch (page) {
                            0 => overview(),
                            1 => conversationPage(),
                            2 => productPage(),
                            3 => insightsPage(),
                            _ => settingsPage(),
                          },
                          const SizedBox(height: 24),
                          const Row(
                            children: [
                              Icon(
                                Icons.shield_outlined,
                                size: 12,
                                color: muted,
                              ),
                              SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  'Conversation signals, not audited accounts. Review observations before making business decisions.',
                                  style: TextStyle(fontSize: 10, color: muted),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
  Widget sidebar() => Container(
    width: 225,
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(right: BorderSide(color: line)),
    ),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Brand(),
            const SizedBox(height: 40),
            const Padding(
              padding: EdgeInsets.only(left: 12, bottom: 15),
              child: Text(
                'YOUR WORKSPACE',
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 1.6,
                  color: muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ...[
              (Icons.grid_view_rounded, tr('Overview', 'आज का हाल')),
              (Icons.forum_outlined, tr('Conversations', 'बातचीत')),
              (Icons.inventory_2_outlined, tr('Products', 'सामान')),
              (
                Icons.auto_awesome_outlined,
                tr('Insights & report', 'सुझाव और रिपोर्ट'),
              ),
            ].indexed.map((e) => navItem(e.$1, e.$2.$1, e.$2.$2)),
            const Spacer(),
            Panel(
              padding: 16,
              color: mint,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.spa_outlined, size: 22, color: green),
                  const SizedBox(height: 10),
                  Text(
                    tr(
                      'Small conversations.\nBigger possibilities.',
                      'छोटी बातें।\nबड़े मौके।',
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Keep doing what you do.\nWe’ll help you spot the patterns.',
                    style: TextStyle(fontSize: 10, color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            navItem(
              4,
              Icons.tune_rounded,
              tr('Shop settings', 'दुकान की सेटिंग'),
            ),
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 10),
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: const Color(0xFFF3E7D3),
                  child: Text(
                    (profile['owner']?.toString().isNotEmpty == true
                            ? profile['owner']
                            : profile['name'] ?? 'S')
                        .toString()
                        .substring(0, 1),
                    style: const TextStyle(color: ink, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile['owner']?.toString().isNotEmpty == true
                            ? profile['owner']
                            : 'Shop owner',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const Text(
                        'Your business companion',
                        style: TextStyle(fontSize: 9, color: muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  Widget navItem(int index, IconData icon, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: page == index ? mint : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: () => setState(() {
          page = index;
        }),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 18, color: page == index ? green : muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: page == index
                        ? FontWeight.w800
                        : FontWeight.w500,
                    color: page == index ? green : muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget topbar(bool desktop) => Container(
    height: 80 + MediaQuery.paddingOf(context).top,
    padding: EdgeInsets.symmetric(horizontal: desktop ? 30 : 18),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: line)),
    ),
    child: SafeArea(
      bottom: false,
      child: Row(
        children: [
          if (!desktop) ...[
            const Brand(compact: true),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile['name'] ?? 'Your shop',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 11,
                      color: muted,
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        (profile['location']?.toString().isNotEmpty == true
                            ? profile['location']
                            : 'Your neighbourhood kirana'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10, color: muted),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (desktop)
            const Text(
              'POWERED BY GEMINI',
              style: TextStyle(fontSize: 9, letterSpacing: 1.5, color: muted),
            ),
          const SizedBox(width: 20),
          PopupMenuButton<String>(
            tooltip: 'Change language',
            initialValue: language,
            onSelected: (s) async {
              if (listening) {
                await voice.stop();
              }
              if (dictationVoice.active) await dictationVoice.stop();
              await stopAudio();
              await prefs.setString('language', s);
              translatedSummary = '';
              if (mounted) {
                setState(() {
                  language = s;
                  listening = false;
                });
              }
            },
            itemBuilder: (_) => languages.entries
                .map((e) => PopupMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            child: Tag(
              languages[language] ?? 'English',
              color: ink,
              icon: Icons.translate,
            ),
          ),
          if (playingAudio)
            IconButton(
              tooltip: 'Stop audio',
              onPressed: stopAudio,
              icon: const Icon(Icons.stop_circle_outlined, color: green),
            ),
          const SizedBox(width: 12),
          IconButton(
            tooltip: 'Shop settings',
            onPressed: () => setState(() {
              page = 4;
            }),
            icon: const Icon(Icons.settings_outlined, size: 20, color: muted),
          ),
        ],
      ),
    ),
  );

  Widget overview() => Column(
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
                  tr(
                    'A little clarity for your day.',
                    'आज की दुकान, एक नज़र में।',
                  ),
                  style: const TextStyle(
                    fontSize: 28,
                    letterSpacing: -1,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  tr(
                    'Your counter conversations, turned into useful business signals.',
                    'काउंटर की बातचीत से काम की जानकारी।',
                  ),
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
              ],
            ),
          ),
          if (MediaQuery.sizeOf(context).width > 1100)
            OutlinedButton.icon(
              onPressed: () => setState(() {
                page = 3;
              }),
              icon: const Icon(Icons.description_outlined, size: 15),
              label: const Text('View report', style: TextStyle(fontSize: 11)),
            ),
        ],
      ),
      const SizedBox(height: 24),
      listeningPanel(),
      const SizedBox(height: 20),
      statCards(),
      const SizedBox(height: 24),
      LayoutBuilder(
        builder: (context, c) {
          final left = Column(
            children: [
              productPanel(limit: 4),
              const SizedBox(height: 22),
              recentPanel(),
            ],
          );
          final right = Column(
            children: [
              opportunityPanel(),
              const SizedBox(height: 22),
              categoryPanel(),
              const SizedBox(height: 22),
              praisePanel(),
            ],
          );
          return c.maxWidth > 850
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 7, child: left),
                    const SizedBox(width: 22),
                    Expanded(flex: 4, child: right),
                  ],
                )
              : Column(children: [left, const SizedBox(height: 22), right]);
        },
      ),
    ],
  );

  Widget listeningPanel() => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: ink,
      borderRadius: BorderRadius.circular(20),
    ),
    child: LayoutBuilder(
      builder: (context, c) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 45,
                height: 45,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  listening ? Icons.graphic_eq : Icons.mic_none_rounded,
                  color: const Color(0xFFCAE2B6),
                  size: 25,
                ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listening
                          ? tr(
                              'Listening to your shop',
                              'आपकी दुकान सुन रहे हैं',
                            )
                          : tr(
                              'Your next insight starts with a conversation.',
                              'अगली बातचीत में छुपा है अगला मौका।',
                            ),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      listening
                          ? 'Conversations become insights every 20 seconds. Pause for private moments.'
                          : tr(
                              'Tap start, put your phone aside, and carry on with your day.',
                              'शुरू करें, फ़ोन रख दें और अपना काम करते रहें।',
                            ),
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: .6),
                      ),
                    ),
                  ],
                ),
              ),
              if (c.maxWidth > 600) ...[
                const SizedBox(width: 15),
                listenButton(),
              ],
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Waveform(
                  active: listening,
                  color: const Color(0xFFBED8AC),
                  height: 28,
                ),
              ),
              const SizedBox(width: 20),
              Text(
                listening ? '●  LISTENING' : '○  READY WHEN YOU ARE',
                style: const TextStyle(
                  color: Color(0xFFBED8AC),
                  fontSize: 8,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          if (c.maxWidth <= 600) ...[
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, child: listenButton()),
          ],
        ],
      ),
    ),
  );
  Widget listenButton() => FilledButton.icon(
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xFFD9E9C9),
      foregroundColor: ink,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
    ),
    onPressed: busy ? null : toggleListening,
    icon: Icon(listening ? Icons.pause_rounded : Icons.mic_rounded, size: 17),
    label: Text(
      listening
          ? tr('Pause listening', 'रोकें')
          : tr('Start listening', 'सुनना शुरू करें'),
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
    ),
  );

  Widget statCards() => LayoutBuilder(
    builder: (context, c) {
      final values = [
        (
          tr('Conversations', 'बातचीत'),
          '${stats['conversations'] ?? 0}',
          'Captured exchanges',
          Icons.forum_outlined,
          green,
        ),
        (
          tr('Purchase signals', 'खरीद के संकेत'),
          '${stats['sales'] ?? 0}',
          'Explicit purchases · reviewable',
          Icons.shopping_bag_outlined,
          const Color(0xFF718661),
        ),
        (
          tr('Missed demand', 'अधूरी मांग'),
          '${stats['stockouts'] ?? 0}',
          'Unavailable product requests',
          Icons.inventory_2_outlined,
          orange,
        ),
        (
          tr('Appreciations', 'तारीफ़'),
          '${stats['praise'] ?? 0}',
          'Positive customer feedback',
          Icons.favorite_border_rounded,
          const Color(0xFFA48BB4),
        ),
      ];
      final count = c.maxWidth > 740 ? 4 : 2;
      return Wrap(
        spacing: 14,
        runSpacing: 14,
        children: values
            .map(
              (v) => SizedBox(
                width: (c.maxWidth - (count - 1) * 14) / count,
                child: Panel(
                  padding: 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              v.$1,
                              style: const TextStyle(
                                fontSize: 11,
                                color: muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Icon(v.$4, color: v.$5, size: 17),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        v.$2,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: ink,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        v.$3,
                        style: const TextStyle(fontSize: 9, color: muted),
                      ),
                    ],
                  ),
                ),
              ),
            )
            .toList(),
      );
    },
  );

  Widget productPanel({int? limit}) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(
          tr('What’s moving off the shelf', 'क्या ज़्यादा बिक रहा है'),
          subtitle: 'Ranked by purchase conversations, not units sold',
          trailing: limit != null
              ? TextButton(
                  onPressed: () => setState(() {
                    page = 2;
                  }),
                  child: const Text(
                    'View all ↗',
                    style: TextStyle(fontSize: 10),
                  ),
                )
              : null,
        ),
        const SizedBox(height: 22),
        if (products.isEmpty)
          emptyState(
            'Your shelves have a story.',
            'Start a session or add a conversation to discover it.',
            Icons.inventory_2_outlined,
          ),
        ...products
            .where((p) => (p['sale'] as num) > 0)
            .take(limit ?? 100)
            .indexed
            .map((entry) {
              final p = entry.$2;
              final max = products.fold<int>(
                1,
                (m, x) => (x['sale'] as num).toInt() > m
                    ? (x['sale'] as num).toInt()
                    : m,
              );
              return InkWell(
                onTap: () => showProduct(p),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 22),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 42,
                        decoration: BoxDecoration(
                          color: [
                            mint,
                            const Color(0xFFFAF0DE),
                            const Color(0xFFF4E9E1),
                            const Color(0xFFE9EFF4),
                          ][entry.$1 % 4],
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          categoryIcon(p['category']),
                          size: 20,
                          color: green,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    p['name'],
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${p['sale']} purchases',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: muted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              p['category'],
                              style: const TextStyle(fontSize: 9, color: muted),
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: (p['sale'] as num) / max,
                                minHeight: 5,
                                backgroundColor: cream,
                                color: entry.$1 == 0
                                    ? green
                                    : const Color(0xFFBDD0AE),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Icon(Icons.chevron_right, color: muted, size: 16),
                    ],
                  ),
                ),
              );
            }),
        const SizedBox(height: 2),
        Row(
          children: [
            const Icon(Icons.info_outline_rounded, size: 12, color: muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '₹${money(stats['amount'] ?? 0)} explicitly mentioned across ${stats['priced_sales'] ?? 0} purchase signals. This is not total revenue.',
                style: const TextStyle(fontSize: 10, color: muted),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  IconData categoryIcon(dynamic cat) => switch (cat) {
    'Dairy' => Icons.water_drop_outlined,
    'Staples' => Icons.grass_rounded,
    'Snacks' => Icons.cookie_outlined,
    'Beverages' => Icons.local_cafe_outlined,
    _ => Icons.shopping_bag_outlined,
  };
  String money(num value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(2);

  List<Map<String, dynamic>> get opportunities =>
      products.where((p) => (p['stockout'] as num) > 0).toList()..sort(
        (a, b) => (b['stockout'] as num).compareTo(a['stockout'] as num),
      );
  Widget opportunityPanel({List<Map<String, dynamic>>? source}) {
    final opportunities = source == null
        ? this.opportunities
        : (source.where((p) => (p['stockout'] as num) > 0).toList()..sort(
            (a, b) => (b['stockout'] as num).compareTo(a['stockout'] as num),
          ));
    return Panel(
      color: const Color(0xFFFCF4E7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lightbulb_outline, size: 19, color: Color(0xFFAB773D)),
              SizedBox(width: 8),
              Text(
                'A little opportunity',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (opportunities.isEmpty)
            const Text(
              'When customers ask for unavailable products, we’ll help you spot the demand.',
              style: TextStyle(fontSize: 12, color: muted),
            )
          else ...[
            Text(
              'Customers are looking for ${opportunities.first['name'].toString().toLowerCase()}.',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                height: 1.4,
                letterSpacing: -.5,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${opportunities.first['stockout']} conversations mention it being unavailable. Consider a small restock and watch demand.',
              style: const TextStyle(fontSize: 11, color: Color(0xFF8B775C)),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFE3D5BE)),
              ),
              onPressed: () => showProduct(opportunities.first),
              icon: const Icon(Icons.arrow_forward, size: 14),
              label: const Text(
                'See the conversations',
                style: TextStyle(fontSize: 10),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget categoryPanel() {
    final categories = Map<String, dynamic>.from(state['categories'] ?? {});
    final total = categories.values.fold<num>(0, (a, b) => a + (b as num));
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeading(
            'The category picture',
            subtitle: 'Share of purchase signals',
          ),
          const SizedBox(height: 18),
          if (total == 0)
            const Text(
              'Categories appear after purchase signals are captured.',
              style: TextStyle(fontSize: 11, color: muted),
            )
          else ...[
            SizedBox(
              height: 12,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Row(
                  children: categories.entries.indexed
                      .map(
                        (e) => Expanded(
                          flex: (e.$2.value as num).toInt(),
                          child: Container(color: categoryColor(e.$1)),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ...categories.entries.indexed.map(
              (e) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: categoryColor(e.$1),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        e.$2.key,
                        style: const TextStyle(fontSize: 11, color: muted),
                      ),
                    ),
                    Text(
                      '${((e.$2.value as num) / total * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color categoryColor(int i) => [
    green,
    const Color(0xFF9BB786),
    orange,
    const Color(0xFFC6D2B9),
    const Color(0xFF9CAEC0),
  ][i % 5];
  Widget praisePanel() {
    final praise = events
        .where((e) => e['kind'] == 'praise' && e['excluded'] == 0)
        .toList();
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.favorite_border, size: 17, color: Color(0xFF9F85B0)),
              SizedBox(width: 8),
              Text(
                'What they appreciate',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            praise.isEmpty
                ? 'Good feedback deserves to be remembered. It will appear here.'
                : '“${praise.first['evidence']}”',
            style: const TextStyle(fontSize: 12, height: 1.7, color: muted),
          ),
          if (praise.isNotEmpty) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () => evidenceDialog(praise.first),
              child: const Text(
                'Read the exchange ↗',
                style: TextStyle(
                  fontSize: 10,
                  color: green,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget recentPanel() => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(
          tr('Heard at your counter', 'काउंटर पर सुनी बातें'),
          subtitle: 'The exchanges behind your insights',
          trailing: TextButton(
            onPressed: () => setState(() {
              page = 1;
            }),
            child: const Text('View all ↗', style: TextStyle(fontSize: 10)),
          ),
        ),
        const SizedBox(height: 12),
        if (conversations.isEmpty)
          emptyState(
            'Ready for your first conversation',
            'Listen to your shop or add a conversation below.',
            Icons.forum_outlined,
          ),
        ...conversations.take(3).map((c) => conversationTile(c)),
        const Divider(height: 22),
        TextButton.icon(
          onPressed: busy ? null : addConversation,
          icon: const Icon(Icons.add_circle_outline, size: 16),
          label: const Text(
            'Add a conversation',
            style: TextStyle(fontSize: 11),
          ),
        ),
      ],
    ),
  );
  Widget conversationTile(Map<String, dynamic> c) {
    final linked = events
        .where((e) => e['conversation'] == c['id'] && e['excluded'] == 0)
        .toList();
    return InkWell(
      onTap: () => conversationDialog(c),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 33,
              height: 33,
              decoration: BoxDecoration(
                color: cream,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                size: 15,
                color: muted,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c['transcript'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1.7,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if ((c['demo_customer'] ?? '').toString().isNotEmpty)
                        Tag('${c['demo_customer']} · fictional', color: muted),
                      if (linked.isNotEmpty)
                        Tag(
                          eventLabels[linked.first['kind']] ?? 'Conversation',
                          color: eventColors[linked.first['kind']] ?? muted,
                        ),
                      Text(
                        '${time(c['created'])} · ${c['source'].toString().startsWith('sample')
                            ? 'Sample'
                            : c['source'].toString().contains('rules')
                            ? 'Basic rules · review needed'
                            : 'AI extracted'}',
                        style: const TextStyle(fontSize: 9, color: muted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 16, color: muted),
          ],
        ),
      ),
    );
  }

  String time(String raw) {
    final d = DateTime.tryParse(raw)?.toLocal();
    if (d == null) {
      return '';
    }
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Widget emptyState(String title, String detail, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Center(
      child: Column(
        children: [
          Icon(icon, color: const Color(0xFFBDCCB8), size: 32),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: muted),
          ),
        ],
      ),
    ),
  );

  Widget conversationPage() {
    final visible = conversations
        .where(
          (c) =>
              c['transcript'].toString().toLowerCase().contains(
                search.toLowerCase(),
              ) &&
              (customerFilter.isEmpty ||
                  c['demo_customer'] == customerFilter) &&
              (filter == 'all' ||
                  events.any(
                    (e) =>
                        e['conversation'] == c['id'] &&
                        e['kind'] == filter &&
                        e['excluded'] == 0,
                  )),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(
          tr('Your counter, in conversation.', 'आपके काउंटर की बातचीत।'),
          subtitle:
              '${conversations.length} captured exchanges · Tap to inspect and correct',
          trailing: IconButton(
            tooltip: 'Add conversation',
            onPressed: busy ? null : addConversation,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ),
        const SizedBox(height: 20),
        if (demoCustomers.isNotEmpty) ...[
          Panel(
            color: mint,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeading(
                  'Meet the test customers',
                  subtitle:
                      'Fictional customers · numbers show their exchanges',
                ),
                const SizedBox(height: 8),
                Text(
                  'Shop owner: ${profile['owner'] ?? 'Suresh Sharma'}',
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All customers'),
                      selected: customerFilter.isEmpty,
                      onSelected: (_) => setState(() {
                        customerFilter = '';
                      }),
                    ),
                    ...demoCustomers.map(
                      (c) => ChoiceChip(
                        label: Text('${c['name']} · ${c['interactions']}'),
                        selected: customerFilter == c['name'],
                        onSelected: (_) => setState(() {
                          customerFilter = c['name'];
                        }),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (voice.playbackSupported && visible.isNotEmpty) ...[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              playButton(
                visible.reversed
                    .map(
                      (c) =>
                          '${c['demo_customer']?.toString().isNotEmpty == true ? 'Fictional customer ${c['demo_customer']}. ' : ''}${c['transcript']}',
                    )
                    .join('\n\n'),
                'Play interactions',
              ),
              if (playingAudio) stopAudioButton(),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Spoken text-to-speech playback, not original customer audio.',
            style: TextStyle(fontSize: 10, color: muted),
          ),
          const SizedBox(height: 16),
        ],
        TextField(
          onChanged: (s) => setState(() {
            search = s;
          }),
          decoration: const InputDecoration(
            hintText: 'Search a product or conversation',
            prefixIcon: Icon(Icons.search, size: 20),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: {'all': 'All conversations', ...eventLabels}.entries
              .map(
                (e) => ChoiceChip(
                  label: Text(e.value, style: const TextStyle(fontSize: 10)),
                  selected: filter == e.key,
                  onSelected: (_) => setState(() {
                    filter = e.key;
                  }),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 20),
        Panel(
          child: Column(
            children: [
              if (visible.isEmpty)
                emptyState(
                  'No matching conversations',
                  'Try another search or add your first exchange.',
                  Icons.search_off,
                ),
              ...visible.map(conversationTile),
            ],
          ),
        ),
      ],
    );
  }

  Widget productPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionHeading(
        tr('Know your shelves.', 'अपने सामान को समझें।'),
        subtitle: 'Purchase signals, requests and feedback by product',
      ),
      const SizedBox(height: 22),
      productPanel(),
      const SizedBox(height: 22),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeading(
              'Demand beyond purchases',
              subtitle: 'Enquiries are opportunities, not confirmed sales',
            ),
            const SizedBox(height: 18),
            if (products
                .where(
                  (p) =>
                      p['request'] + p['stockout'] + p['price_objection'] > 0,
                )
                .isEmpty)
              emptyState(
                'The next opportunity will appear here',
                'We watch for requests, availability and price concerns.',
                Icons.lightbulb_outline,
              ),
            ...products
                .where(
                  (p) =>
                      p['request'] + p['stockout'] + p['price_objection'] > 0,
                )
                .map(
                  (p) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(categoryIcon(p['category']), color: green),
                    title: Text(
                      p['name'],
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '${p['request']} enquiries · ${p['stockout']} unavailable · ${p['price_objection']} price concerns',
                      style: const TextStyle(fontSize: 11, color: muted),
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 16),
                    onTap: () => showProduct(p),
                  ),
                ),
          ],
        ),
      ),
    ],
  );

  String get summary => insightsReport.summary(profile['name'] ?? 'Your shop');

  Future<void> readReport({bool listen = false}) => perform(() async {
    await stopAudio();
    final source = summary;
    final locale = language;
    final target = api;
    String translated = source;
    if (locale != 'en') {
      if (summaryTranslated) {
        translated = translatedSummary;
      } else {
        final result = await target!.post('/api/summary', {
          'text': source,
          'language': locale,
        });
        if (result['text'] is! String ||
            (result['text'] as String).trim().isEmpty) {
          throw Exception('The translated report was empty. Please retry.');
        }
        translated = result['text'];
      }
    }
    if (!mounted ||
        !identical(api, target) ||
        language != locale ||
        summary != source) {
      return;
    }
    setState(() {
      translatedSummary = translated;
      translatedSource = source;
      translatedLanguage = locale;
    });
    if (listen) await startPlayback(translated, locale);
  });

  Future<void> changeReportTimeline(ReportTimeline timeline) async {
    await stopAudio();
    if (!mounted) return;
    final dates = reportPeriod(timeline, reportAnchor);
    setState(() {
      reportAllDates = false;
      reportTimeline = timeline;
      reportStart = dates.start;
      reportEnd = dates.end;
    });
  }

  Future<void> showAllReportDates() async {
    await stopAudio();
    if (mounted) setState(() => reportAllDates = true);
  }

  Future<void> chooseReportDates() async {
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 1, 12, 31),
      initialDateRange: DateTimeRange(
        start: insightsReport.start,
        end: insightsReport.end,
      ),
      helpText: 'Select report dates (up to one year)',
    );
    if (selected == null || !mounted) return;
    if (selected.end.difference(selected.start).inDays > 365) {
      setState(() => error = 'Choose a report date range of up to one year.');
      return;
    }
    await stopAudio();
    if (mounted) {
      setState(() {
        reportAllDates = false;
        reportAnchor = calendarDay(selected.end);
        reportStart = calendarDay(selected.start);
        reportEnd = calendarDay(selected.end);
      });
    }
  }

  Widget insightsPage() {
    final report = insightsReport;
    final products = report.products;
    final events = report.events;
    final stats = report.stats;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(
          tr(
            'Good conversations. Better decisions.',
            'अच्छी बातचीत, बेहतर फ़ैसले।',
          ),
          subtitle:
              '${reportAllDates ? 'All dates' : report.label} report · ${report.dates}',
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: const Text('All dates'),
              selected: reportAllDates,
              onSelected: busy ? null : (_) => showAllReportDates(),
            ),
            ...ReportTimeline.values.map(
              (timeline) => ChoiceChip(
                label: Text(switch (timeline) {
                  ReportTimeline.daily => 'Daily',
                  ReportTimeline.weekly => 'Weekly',
                  ReportTimeline.monthly => 'Monthly',
                }),
                selected: !reportAllDates && reportTimeline == timeline,
                onSelected: busy ? null : (_) => changeReportTimeline(timeline),
              ),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : chooseReportDates,
              icon: const Icon(Icons.date_range_outlined, size: 18),
              label: Text(
                '${reportAllDates ? 'Choose dates · ' : ''}${report.dates}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'All dates matches the other pages. Daily, Weekly and Monthly filter around the selected reference date. Dates are inclusive in your device timezone; weeks start on Monday.',
          style: TextStyle(fontSize: 11, color: muted),
        ),
        const SizedBox(height: 12),
        Text(
          '${report.stats['conversations']} of ${conversations.length} conversations in this shop are included. Reference date: ${reportDate(reportAnchor)}.',
          style: const TextStyle(fontSize: 12, color: muted),
        ),
        if (report.conversations.isEmpty && conversations.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'No conversations fall within these dates. Your saved analytics are still available; choose All dates to include them.',
            style: TextStyle(color: orange, fontSize: 12),
          ),
          TextButton(
            onPressed: busy ? null : () => showAllReportDates(),
            child: const Text('Show all saved analytics'),
          ),
        ],
        const SizedBox(height: 20),
        Panel(
          color: mint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Tag('YOUR SHOP BRIEF', icon: Icons.auto_awesome),
              const SizedBox(height: 18),
              SelectableText(
                displaySummary,
                style: const TextStyle(fontSize: 14, height: 1.9),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: displaySummary),
                      );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Shop summary copied')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy summary'),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => readReport(),
                    icon: const Icon(Icons.translate, size: 17),
                    label: Text('Read in ${languages[language]}'),
                  ),
                  if (voice.playbackSupported)
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => readReport(listen: true),
                      icon: const Icon(Icons.play_circle_outline, size: 18),
                      label: Text('Listen in ${languages[language]}'),
                    ),
                  if (playingAudio) stopAudioButton(),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Playback uses voices available on your device. Other languages are translated with Gemini before reading aloud.',
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        opportunityPanel(source: products),
        const SizedBox(height: 22),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeading(
                'A useful next step',
                subtitle: 'Based on your conversations, not a forecast',
              ),
              const SizedBox(height: 16),
              ...products
                  .where((p) => (p['request'] as num) > 0)
                  .take(3)
                  .map(
                    (p) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.add_business_outlined,
                        color: green,
                      ),
                      title: Text(
                        'Ask your supplier about ${p['name']}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        '${p['request']} enquiries captured. Try a small quantity before committing to stock.',
                        style: const TextStyle(fontSize: 11, color: muted),
                      ),
                      onTap: () => showProduct(p),
                    ),
                  ),
              if (!products.any((p) => p['request'] > 0))
                const Text(
                  'Capture more conversations to discover new product requests.',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeading(
                'Keep the insights honest',
                subtitle:
                    '${stats['review'] ?? 0} observations waiting for your review',
              ),
              const SizedBox(height: 12),
              ...events
                  .where((e) => e['reviewed'] == 0 && e['excluded'] == 0)
                  .take(5)
                  .map(eventTile),
              if (events.isEmpty)
                const Text(
                  'No observations yet.',
                  style: TextStyle(color: muted),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget eventTile(Map<String, dynamic> e) => ListTile(
    contentPadding: EdgeInsets.zero,
    onTap: () => evidenceDialog(e),
    leading: Icon(
      e['reviewed'] == 1 ? Icons.verified_outlined : Icons.fact_check_outlined,
      color: eventColors[e['kind']],
      size: 21,
    ),
    title: Text(
      e['product'],
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
    ),
    subtitle: Text(
      '“${e['evidence']}”',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 11, color: muted),
    ),
    trailing: Tag(
      eventLabels[e['kind']] ?? 'Other',
      color: eventColors[e['kind']] ?? muted,
    ),
  );

  Future<void> conversationDialog(
    Map<String, dynamic> c,
  ) async => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Behind the insight'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Tag(
                c['source'].toString().startsWith('sample')
                    ? 'SAMPLE CONVERSATION'
                    : c['source'].toString().contains('rules')
                    ? 'BASIC RULES · PLEASE REVIEW'
                    : 'AI EXTRACTION',
                color: muted,
              ),
              const SizedBox(height: 18),
              SelectableText(
                c['transcript'],
                style: const TextStyle(fontSize: 14, height: 1.9),
              ),
              if (voice.playbackSupported) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    playButton(
                      '${c['demo_customer']?.toString().isNotEmpty == true ? 'Fictional customer ${c['demo_customer']}. ' : ''}${c['transcript']}',
                      'Play interaction',
                    ),
                    stopAudioButton(),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Text-to-speech playback of this transcript.',
                  style: TextStyle(fontSize: 10, color: muted),
                ),
              ],
              const SizedBox(height: 20),
              const Divider(),
              const Text(
                'EXTRACTED OBSERVATIONS',
                style: TextStyle(fontSize: 10, letterSpacing: 1, color: muted),
              ),
              ...events
                  .where((e) => e['conversation'] == c['id'])
                  .map(eventTile),
              if (!events.any((e) => e['conversation'] == c['id']))
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'No supported product signals found. The transcript is preserved.',
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Close'),
        ),
      ],
    ),
  );
  Future<void> showProduct(Map<String, dynamic> p) async => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(p['name']),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${p['sale']} purchases · ${p['request']} enquiries · ${p['stockout']} unavailable',
                style: const TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 18),
              ...events
                  .where((e) => e['product'] == p['name'] && e['excluded'] == 0)
                  .map(eventTile),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Close'),
        ),
      ],
    ),
  );
  Future<void> evidenceDialog(Map<String, dynamic> e) async {
    String kind = e['kind'];
    bool excluded = e['excluded'] == 1;
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text('Review ${e['product']}'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SUPPORTING WORDS',
                    style: TextStyle(
                      fontSize: 10,
                      color: muted,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SelectableText(
                    '“${e['evidence']}”',
                    style: const TextStyle(fontSize: 15, height: 1.8),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Model assessment: ${e['confidence']} confidence. This is not a measured probability.',
                    style: const TextStyle(fontSize: 11, color: muted),
                  ),
                  const SizedBox(height: 18),
                  DropdownButtonFormField<String>(
                    initialValue: kind,
                    decoration: const InputDecoration(
                      labelText: 'What happened?',
                    ),
                    items: eventLabels.entries
                        .map(
                          (x) => DropdownMenuItem(
                            value: x.key,
                            child: Text(x.value),
                          ),
                        )
                        .toList(),
                    onChanged: (s) => update(() {
                      kind = s!;
                    }),
                  ),
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Exclude from insights',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: excluded,
                    onChanged: (s) => update(() {
                      excluded = s!;
                    }),
                  ),
                  const Text(
                    'Changing the type clears any extracted amount and quantity. Your totals will update immediately.',
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save correction'),
            ),
          ],
        ),
      ),
    );
    if (save == true) {
      await perform(() async {
        state = await api!.post('/api/event', {
          'id': e['id'],
          'kind': kind,
          'excluded': excluded,
        });
      });
    }
  }

  Future<void> addConversation() async {
    final controller = TextEditingController();
    String validation = '';
    bool dictating = false;
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Add a counter conversation'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Record with Gemini or paste an exchange. Audio is sent to Gemini for transcription. Keep the customer’s request and the owner’s reply together.',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: listening
                      ? null
                      : () async {
                          dictationChanged = () {
                            if (ctx.mounted) {
                              update(() {
                                dictating = dictationVoice.active;
                              });
                            }
                          };
                          await geminiDictation(controller);
                          if (ctx.mounted) {
                            update(() {
                              dictating = dictationVoice.active;
                            });
                          }
                        },
                  icon: Icon(dictating ? Icons.stop : Icons.mic_none, size: 17),
                  label: Text(
                    dictating ? 'Finish dictating' : 'Record with Gemini',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  maxLines: 6,
                  decoration: InputDecoration(
                    hintText: 'Customer: Do you have curd?\nOwner: Sorry, curd is out of stock.',
                    errorText: validation.isEmpty ? null : validation,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  health['ai'] == true
                      ? 'Gemini key configured. Transcription needs a successful Gemini response.'
                      : 'No AI key: basic English/Hindi product rules only. Unknown products remain in the transcript for review.',
                  style: const TextStyle(fontSize: 10, color: muted),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: dictating
                  ? null
                  : () {
                      if (controller.text.trim().isEmpty) {
                        update(() {
                          validation = 'Please add a conversation';
                        });
                      } else {
                        Navigator.pop(ctx, true);
                      }
                    },
              child: const Text('Find insights'),
            ),
          ],
        ),
      ),
    );
    if (dictationVoice.active) await dictationVoice.stop();
    dictationChanged = null;
    if (submitted == true) {
      await perform(() async {
        final result = await api!.post('/api/conversation', {
          'text': controller.text,
          'request_id': const Uuid().v4(),
        });
        await refresh();
        if (mounted) {
          final count = result['events'] as int? ?? 0;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                count == 0
                    ? 'Conversation saved. No supported product signals found. Review it in Conversations.'
                    : 'Conversation saved with $count product signals using ${result['analysis'] == 'gemini' ? 'Gemini' : 'basic rules'}.',
              ),
            ),
          );
        }
      });
    }
    controller.dispose();
  }

  Widget settingsPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SectionHeading(
        'A shop that feels like yours.',
        subtitle: 'Business profile, connection and data controls',
      ),
      const SizedBox(height: 24),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeading(
              profile['name'] ?? 'Your shop',
              subtitle: profile['location'] ?? '',
              trailing: IconButton(
                tooltip: 'Edit profile',
                onPressed: () {
                  draft = profile;
                  perform(reviewProfile);
                },
                icon: const Icon(Icons.edit_outlined, size: 18),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              profile['description'] ?? '',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: (profile['products'] as List? ?? [])
                  .map((p) => Tag(p.toString(), color: muted))
                  .toList(),
            ),
            const SizedBox(height: 16),
            Text(
              'Your goal: ${profile['goals'] ?? ''}',
              style: const TextStyle(fontSize: 12, color: muted),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeading('Your connections'),
            const SizedBox(height: 18),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.auto_awesome_outlined, color: green),
              title: const Text(
                'Gemini transcription & multilingual analysis',
                style: TextStyle(fontSize: 13),
              ),
              trailing: Tag(
                health['ai'] == true ? 'Key configured' : 'Basic rules only',
                color: health['ai'] == true ? green : orange,
              ),
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Shop server', style: TextStyle(fontSize: 13)),
              subtitle: Text(
                api!.base,
                style: const TextStyle(fontSize: 11, color: muted),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: connectionDialog,
            ),
            const Text(
              'Your Gemini API key belongs on the server, never in the app. Your shop access token stays on this device; keep browser/device data to retain access.',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeading('Your conversations, your control'),
            const SizedBox(height: 14),
            const Text(
              'Inform customers before listening. Pause whenever a conversation becomes private. Raw audio is used only for transcription and is not stored by this server. Your transcripts and extracted observations are saved until you delete them.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: busy ? null : clearConversations,
              icon: const Icon(Icons.delete_outline, size: 17),
              label: const Text('Delete all conversations'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: busy
                  ? null
                  : sample
                  ? startOwnShop
                  : openSample,
              child: Text(
                sample ? 'Switch to your shop' : 'Switch to demo shop',
              ),
            ),
          ],
        ),
      ),
    ],
  );
  Future<void> clearConversations() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete all conversations?'),
        content: const Text(
          'This permanently removes your transcripts and insights from this shop. Your business profile stays.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep them'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete conversations'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await perform(() async {
        await voice.stop();
        listening = false;
        state = await api!.post('/api/clear', {});
      });
    }
  }

  Future<void> startOwnShop() => perform(() async {
    await voice.stop();
    await stopAudio();
    listening = false;
    final token = await prefs.getString('real_token') ?? const Uuid().v4();
    final target = ShopApi(token, base: api!.base);
    final nextState = await target.get('/api/state');
    await prefs.setString('real_token', token);
    await prefs.setString('shop_token', token);
    await prefs.setBool('sample', false);
    setState(() {
      api = target;
      state = nextState;
      stage = profile.isNotEmpty ? 2 : 1;
      sample = false;
      listening = false;
      setupController.clear();
      page = 0;
      customerFilter = '';
    });
  });

  Future<void> connectionDialog() async {
    final controller = TextEditingController(text: api!.base);
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Connect to your shop server'),
        content: SizedBox(
          width: 450,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'On a real Android phone, enter your computer’s local IP address (same Wi-Fi), or your HTTPS server address. Emulator: http://10.0.2.2:8080.',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Server URL',
                  hintText: 'http://192.168.1.10:8080',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Connect'),
          ),
        ],
      ),
    );
    if (save == true) {
      await perform(() async {
        final uri = Uri.tryParse(controller.text.trim());
        if (uri == null ||
            !['http', 'https'].contains(uri.scheme) ||
            uri.host.isEmpty) {
          throw Exception('Enter a valid http:// or https:// server URL.');
        }
        final candidate = ShopApi(api!.token, base: controller.text.trim());
        final h = await candidate.get('/api/health');
        final s = await candidate.get('/api/state');
        await voice.stop();
        api = candidate;
        health = h;
        state = s;
        listening = false;
        await prefs.setString('server', api!.base);
      });
    }
    controller.dispose();
  }
}
