import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:signature/signature.dart';
import 'package:confetti/confetti.dart';
import 'dart:math';
import 'adaptive_assessment_system.dart';
import 'memory_retention_system.dart';
import 'gamification_system.dart';
import 'visit_tracking_system.dart';

// Assuming Point is a custom class from the 'signature' package

class LetterTracingGame extends StatefulWidget {
  final String nickname;
  const LetterTracingGame({super.key, required this.nickname});

  @override
  State<LetterTracingGame> createState() => _LetterTracingGameState();
}

class _LetterTracingGameState extends State<LetterTracingGame>
    with SingleTickerProviderStateMixin {
  final SignatureController _signatureController = SignatureController(
    penStrokeWidth: 8,
    penColor: Colors.black,
    exportBackgroundColor: Colors.transparent,
  );

  final FlutterTts _flutterTts = FlutterTts();
  final VisitTrackingSystem _visitTrackingSystem = VisitTrackingSystem();
  late ConfettiController _confettiController;
  late AnimationController _rumbleController;
  late Animation<Offset> _rumbleAnimation;

  List<String> letters = List.generate(26, (i) => String.fromCharCode(65 + i));
  List<bool> isLetterTraced = List.filled(26, false);
  int _currentIndex = 0;
  int _successfulTraces = 0; // Track successful traces

  // Adaptive Assessment System
  bool _useAdaptiveMode = true;
  final GamificationSystem _gamificationSystem = GamificationSystem();

  // Reference to the Signature Pad's RenderBox for coordinate validation
  final GlobalKey _signaturePadKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _setupTTS();
    _initializeAdaptiveMode();
    _trackVisit();
    _confettiController = ConfettiController(
      duration: const Duration(seconds: 3),
    );
    _rumbleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _rumbleAnimation = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(0.02, 0), // Slight horizontal shake
    ).animate(
      CurvedAnimation(parent: _rumbleController, curve: Curves.easeInOut),
    )..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _rumbleController.reverse();
      } else if (status == AnimationStatus.dismissed) {
        _rumbleController.forward();
      }
    });
    _rumbleController.forward();
    letters.shuffle(Random()); // Randomize letter order
  }

  Future<void> _trackVisit() async {
    try {
      await _visitTrackingSystem.trackVisit(
        nickname: widget.nickname,
        itemType: 'lesson',
        itemName: 'Letter Tracing Game',
        moduleName: 'Functional Academics',
      );
      print('Visit tracked for Letter Tracing Game');
    } catch (e) {
      print('Error tracking visit: $e');
    }
  }

  Future<void> _setupTTS() async {
    try {
      await _flutterTts.setLanguage("en-US");
      await _flutterTts.setSpeechRate(0.5);
      await _flutterTts.setPitch(1.5);
      await _flutterTts.setVolume(1.0);
      _speakLetter();
    } catch (e) {
      print('Error setting up TTS: $e');
    }
  }

  Future<void> _speakLetter() async {
    try {
      final String letter = letters[_currentIndex];
      await _flutterTts.stop();
      await _flutterTts.speak("Letter $letter");
    } catch (e) {
      print('Error speaking letter: $e');
    }
  }

  // REVERTED & CORRECTED: Check Tracing Logic - Now strictly requires correct validation.
  Future<void> _checkTracing() async {
    print('🎯 Checking tracing...');
    await Future.delayed(const Duration(milliseconds: 200));
    final points = _signatureController.points;

    if (points.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please trace the letter first!'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    // --- REVERTED MODIFICATION ---
    // The tracing MUST be validated as correct.
    bool isValidTrace = _validateLetterTrace(
      points.map((p) => p!.offset).toList(),
      letters[_currentIndex],
    );
    // --- END REVERTED MODIFICATION ---

    if (isValidTrace) {
      print('✅ Trace is valid! Moving to next letter');
      setState(() {
        final originalLetterIndex =
            letters[_currentIndex].codeUnitAt(0) - 'A'.codeUnitAt(0);
        if (originalLetterIndex >= 0 &&
            originalLetterIndex < isLetterTraced.length) {
          isLetterTraced[originalLetterIndex] = true;
        }

        _successfulTraces++; // Increment successful trace count
      });

      // Show success feedback
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white),
              const SizedBox(width: 8),
              Text('Great! You traced ${letters[_currentIndex]} correctly! 🎉'),
            ],
          ),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 2),
        ),
      );

      // Move to next letter only if valid
      await Future.delayed(const Duration(milliseconds: 600));
      if (_currentIndex < letters.length - 1) {
        setState(() {
          _currentIndex++;
          _signatureController.clear();
        });
        await _speakLetter();
      } else {
        _showCompletionDialog();
        _saveToAdaptiveAssessment();
        _saveToMemoryRetention();
      }
    } else {
      // ❌ Trace is invalid - DO NOT PROCEED TO NEXT LETTER
      print('❌ Trace is invalid - User needs to retry.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                'Try again! Make sure to trace the letter ${letters[_currentIndex]} carefully.',
              ),
            ],
          ),
          backgroundColor:
              Colors.red, // Changed to Red for clearer error feedback
          duration: const Duration(seconds: 3),
        ),
      );
      _signatureController.clear(); // Clear so user can retry
    }
  }

  // --- Strict Tracing Validation Logic ---
  bool _validateLetterTrace(List<Offset> points, String letter) {
  final box = _signaturePadKey.currentContext?.findRenderObject() as RenderBox?;
  if (box == null || points.length < 20) return false;

  final Size canvasSize = box.size;

  // normalize user drawing
  List<Offset> user = _normalizePoints(points, canvasSize);

  // resample to fixed number of points
  user = _resample(user, 64);

  // get template path
  List<Offset> template = _getTemplatePath(letter);
  if (template.isEmpty) return true;

  template = _resample(template, 64);

  double error = _pathDistance(user, template);

  print("LETTER $letter ERROR: $error");

  return error < 0.28;
}


  void _onNextLetter() {
    // If the user skips, we treat it as an untraced letter.
    if (_currentIndex < letters.length - 1) {
      setState(() {
        _currentIndex++;
        _signatureController.clear();
      });
      _speakLetter();
    } else {
      _showCompletionDialog();
    }
  }

  void _onPreviousLetter() {
    if (_currentIndex > 0) {
      setState(() {
        _currentIndex--;
        _signatureController.clear();
      });
      _speakLetter();
    }
  }

  void _eraseTracing() {
    _signatureController.clear();
  }

  void _showCompletionDialog() {
    _confettiController.play();
    final double successRate = (_successfulTraces / letters.length) * 100;
    String overallFeedback;
    if (successRate >= 80) {
      overallFeedback =
          "Excellent work! You traced ${successRate.toStringAsFixed(0)}% of the letters accurately. Keep it up!";
    } else if (successRate >= 50) {
      overallFeedback =
          "Good effort! You traced ${successRate.toStringAsFixed(0)}% of the letters well. Practice more for perfection!";
    } else {
      overallFeedback =
          "Nice try! You traced ${successRate.toStringAsFixed(0)}% of the letters. Try again to improve your skills!";
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (_) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: screenHeight * 0.9,
                maxWidth: screenWidth * 0.9,
              ),
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  ConfettiWidget(
                    confettiController: _confettiController,
                    blastDirectionality: BlastDirectionality.explosive,
                    shouldLoop: false,
                    colors: const [
                      Colors.red,
                      Colors.blue,
                      Colors.green,
                      Colors.yellow,
                      Colors.purple,
                    ],
                  ),
                  Padding(
                    padding: EdgeInsets.all(screenWidth * 0.06),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.star,
                            size: screenWidth * 0.2,
                            color: Colors.amber,
                          ),
                          SizedBox(height: screenHeight * 0.02),
                          Text(
                            "You have finished the game!",
                            style: TextStyle(
                              fontSize: screenWidth * 0.07,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF2C3E50),
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: screenHeight * 0.02),
                          Text(
                            "Letter-by-Letter Feedback:",
                            style: TextStyle(
                              fontSize: screenWidth * 0.055,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF2C3E50),
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: screenHeight * 0.01),
                          GridView.builder(
                            shrinkWrap: true,
                            physics:
                                const NeverScrollableScrollPhysics(), // Important!
                            itemCount: isLetterTraced.length,
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2, // Two items per row
                                  childAspectRatio:
                                      4.0, // Adjust aspect ratio for a wider cell
                                  crossAxisSpacing: screenWidth * 0.02,
                                  mainAxisSpacing: screenHeight * 0.01,
                                ),
                            itemBuilder: (context, index) {
                              final letter = String.fromCharCode(65 + index);
                              return Text(
                                "$letter: ${isLetterTraced[index] ? 'Traced' : 'Not traced'}",
                                style: TextStyle(
                                  fontSize: screenWidth * 0.04,
                                  color:
                                      isLetterTraced[index]
                                          ? Colors.green
                                          : Colors.red,
                                ),
                                textAlign: TextAlign.left,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              );
                            },
                          ),
                          SizedBox(height: screenHeight * 0.02),
                          Text(
                            overallFeedback,
                            style: TextStyle(
                              fontSize: screenWidth * 0.05,
                              color: const Color(0xFF2C3E50),
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: screenHeight * 0.03),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF5DB2FF),
                              padding: EdgeInsets.symmetric(
                                horizontal: screenWidth * 0.1,
                                vertical: screenHeight * 0.022,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            onPressed: () {
                              try {
                                _flutterTts.stop();
                                Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).pop();
                                Navigator.pop(context);
                              } catch (e) {
                                print('Error navigating back: $e');
                                Navigator.pop(context);
                              }
                            },
                            child: Text(
                              "Back to Games",
                              style: TextStyle(
                                fontSize: screenWidth * 0.055,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }
// ================= PATH MATCHING ALGORITHM =================

List<Offset> _normalizePoints(List<Offset> pts, Size size) {

  List<Offset> normalized =
      pts.map((p) => Offset(p.dx / size.width, p.dy / size.height)).toList();

  double minX = normalized.first.dx;
  double maxX = normalized.first.dx;
  double minY = normalized.first.dy;
  double maxY = normalized.first.dy;

  for (final p in normalized) {
    if (p.dx < minX) minX = p.dx;
    if (p.dx > maxX) maxX = p.dx;
    if (p.dy < minY) minY = p.dy;
    if (p.dy > maxY) maxY = p.dy;
  }

  double width = maxX - minX;
  double height = maxY - minY;

  if (width == 0 || height == 0) return normalized;

  return normalized.map((p) {
    double x = (p.dx - minX) / width;
    double y = (p.dy - minY) / height;
    return Offset(x, y);
  }).toList();
}


List<Offset> _resample(List<Offset> points, int targetCount) {
  if (points.length < 2) return points;

  double pathLength = 0;
  for (int i = 1; i < points.length; i++) {
    pathLength += (points[i] - points[i - 1]).distance;
  }

  double interval = pathLength / (targetCount - 1);
  double D = 0;

  List<Offset> newPoints = [points.first];

  for (int i = 1; i < points.length; i++) {
    double d = (points[i] - points[i - 1]).distance;
    if ((D + d) >= interval) {
      double t = (interval - D) / d;
      Offset newPoint = Offset(
        points[i - 1].dx + t * (points[i].dx - points[i - 1].dx),
        points[i - 1].dy + t * (points[i].dy - points[i - 1].dy),
      );
      newPoints.add(newPoint);
      points.insert(i, newPoint);
      D = 0;
    } else {
      D += d;
    }
  }

  while (newPoints.length < targetCount) {
    newPoints.add(points.last);
  }

  return newPoints;
}

double _pathDistance(List<Offset> a, List<Offset> b) {
  double total = 0;
  for (int i = 0; i < a.length; i++) {
    total += (a[i] - b[i]).distance;
  }
  return total / a.length;
}

List<Offset> _getTemplatePath(String letter) {
  switch (letter) {

    case 'A':
      return [
        Offset(.30,.90), Offset(.50,.10), Offset(.70,.90),
        Offset(.45,.55), Offset(.55,.55)
      ];

    case 'B':
      return [
        Offset(.30,.10), Offset(.30,.90),
        Offset(.60,.25), Offset(.60,.50), Offset(.60,.75),
        Offset(.30,.50)
      ];

    case 'C':
      return [
        Offset(.75,.20), Offset(.60,.10), Offset(.40,.15),
        Offset(.25,.40), Offset(.25,.60), Offset(.40,.85),
        Offset(.60,.90), Offset(.75,.80)
      ];

    case 'D':
      return [
        Offset(.30,.10), Offset(.30,.90),
        Offset(.65,.25), Offset(.65,.75), Offset(.30,.90)
      ];

    case 'E':
      return [
        Offset(.70,.10), Offset(.30,.10), Offset(.30,.90),
        Offset(.70,.90), Offset(.30,.50), Offset(.60,.50)
      ];

    case 'F':
      return [
        Offset(.30,.10), Offset(.30,.90),
        Offset(.70,.10), Offset(.30,.50), Offset(.60,.50)
      ];

    case 'G':
      return [
        Offset(.75,.25), Offset(.60,.10), Offset(.40,.15),
        Offset(.25,.40), Offset(.25,.65), Offset(.40,.85),
        Offset(.60,.90), Offset(.75,.75), Offset(.55,.75)
      ];

    case 'H':
      return [
        Offset(.30,.10), Offset(.30,.90),
        Offset(.70,.10), Offset(.70,.90),
        Offset(.30,.50), Offset(.70,.50)
      ];

    case 'I':
      return [
        Offset(.50,.10), Offset(.50,.90)
      ];

    case 'J':
      return [
        Offset(.70,.10), Offset(.70,.75),
        Offset(.55,.90), Offset(.35,.85)
      ];

    case 'K':
      return [
        Offset(.30,.10), Offset(.30,.90),
        Offset(.70,.10), Offset(.30,.50), Offset(.70,.90)
      ];

    case 'L':
      return [
        Offset(.30,.10), Offset(.30,.90), Offset(.75,.90)
      ];

    case 'M':
      return [
        Offset(.25,.90), Offset(.25,.10),
        Offset(.50,.55),
        Offset(.75,.10), Offset(.75,.90)
      ];

    case 'N':
      return [
        Offset(.30,.90), Offset(.30,.10),
        Offset(.70,.90), Offset(.70,.10)
      ];

    case 'O':
      return [
        Offset(.50,.10), Offset(.70,.20), Offset(.75,.50),
        Offset(.70,.80), Offset(.50,.90), Offset(.30,.80),
        Offset(.25,.50), Offset(.30,.20), Offset(.50,.10)
      ];

    case 'P':
      return [
        Offset(.30,.90), Offset(.30,.10),
        Offset(.65,.20), Offset(.65,.45), Offset(.30,.50)
      ];

    case 'Q':
      return [
        Offset(.50,.10), Offset(.70,.20), Offset(.75,.50),
        Offset(.70,.80), Offset(.50,.90), Offset(.30,.80),
        Offset(.25,.50), Offset(.30,.20), Offset(.50,.10),
        Offset(.60,.75), Offset(.75,.90)
      ];

    case 'R':
      return [
        Offset(.30,.90), Offset(.30,.10),
        Offset(.65,.20), Offset(.65,.45), Offset(.30,.50),
        Offset(.65,.90)
      ];

    case 'S':
      return [
        Offset(.70,.20), Offset(.50,.10), Offset(.30,.20),
        Offset(.60,.50), Offset(.30,.80), Offset(.50,.90), Offset(.70,.80)
      ];

    case 'T':
      return [
        Offset(.20,.10), Offset(.80,.10),
        Offset(.50,.10), Offset(.50,.90)
      ];

    case 'U':
      return [
        Offset(.30,.10), Offset(.30,.75),
        Offset(.50,.90), Offset(.70,.75), Offset(.70,.10)
      ];

    case 'V':
      return [
        Offset(.30,.10), Offset(.50,.90), Offset(.70,.10)
      ];

    case 'W':
      return [
        Offset(.20,.10), Offset(.35,.90),
        Offset(.50,.40), Offset(.65,.90),
        Offset(.80,.10)
      ];

    case 'X':
      return [
        Offset(.30,.10), Offset(.70,.90),
        Offset(.70,.10), Offset(.30,.90)
      ];

    case 'Y':
      return [
        Offset(.30,.10), Offset(.50,.50), Offset(.70,.10),
        Offset(.50,.50), Offset(.50,.90)
      ];

    case 'Z':
      return [
        Offset(.30,.10), Offset(.75,.10),
        Offset(.30,.90), Offset(.75,.90)
      ];

    default:
      return [];
  }
}


  @override
void dispose() {
    _signatureController.dispose();
    _flutterTts.stop();
    _confettiController.dispose();
    _rumbleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String currentLetter = letters[_currentIndex];
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    final double verticalSpacing = screenHeight * 0.015;
    final double buttonHeight = screenHeight * 0.06;

    // Responsive variables for "Go Back" button (Matching LearnTheAlphabets.dart)
    final bool isSmall = screenWidth < 400;
    final double backButtonHeight = isSmall ? 50.0 : 60.0;
    final double backButtonWidth = isSmall ? 140.0 : 180.0;
    final double backButtonFont = isSmall ? 20.0 : 25.0;

    return Scaffold(
      backgroundColor: const Color(0xFFEFE9D5),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: screenWidth * 0.06,
              vertical: screenHeight * 0.02,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                // TOP SECTION (Go Back Button, Index, Title)
                Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: backButtonWidth,
                    height: backButtonHeight,
                    child: ElevatedButton(
                      onPressed: () {
                        try {
                          _flutterTts.stop();
                          Navigator.pop(context);
                        } catch (e) {
                          print('Error navigating back: $e');
                          Navigator.pop(context);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4A4E69),
                        padding: EdgeInsets.symmetric(
                          vertical: isSmall ? 12 : 15,
                          horizontal: isSmall ? 16 : 20,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Go Back',
                        style: TextStyle(
                          fontSize: backButtonFont,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: verticalSpacing),
                Text(
                  '${_currentIndex + 1}/26',
                  style: TextStyle(
                    fontSize: screenWidth * 0.06,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF2C3E50),
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: verticalSpacing),
                Text(
                  'Trace the Letters',
                  style: TextStyle(
                    fontSize: screenWidth * 0.08,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF4A4E69),
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: verticalSpacing * 2),
                Text(
                  'Trace the letter:',
                  style: TextStyle(
                    fontSize: screenWidth * 0.06,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF2C3E50),
                  ),
                  textAlign: TextAlign.center,
                ),

                SizedBox(height: verticalSpacing),

                // MIDDLE SECTION (Letter and Tracing Pad)
                AnimatedBuilder(
                  animation: _rumbleAnimation,
                  builder: (context, child) {
                    return Transform.translate(
                      offset: _rumbleAnimation.value,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            currentLetter,
                            style: TextStyle(
                              fontSize: screenWidth * 0.3,
                              color: Colors.black26,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          SizedBox(width: screenWidth * 0.02),
                          GestureDetector(
                            onTap: _speakLetter,
                            child: Container(
                              padding: EdgeInsets.all(screenWidth * 0.03),
                              decoration: BoxDecoration(
                                color: const Color(0xFF4A4E69),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 6,
                                    offset: const Offset(2, 2),
                                  ),
                                ],
                              ),
                              child: Icon(
                                Icons.volume_up,
                                size: screenWidth * 0.08,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                SizedBox(height: verticalSpacing),
                // SIGNATURE PAD - Added GlobalKey for validation context
                Container(
                  key: _signaturePadKey, // Added key here
                  height:
                      screenHeight * 0.4, // Reduced height for scrollability
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: Colors.black),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Signature(
                    controller: _signatureController,
                    backgroundColor: Colors.transparent,
                  ),
                ),

                SizedBox(height: verticalSpacing * 2),

                // BOTTOM SECTION (Control Buttons)
                Wrap(
                  spacing: screenWidth * 0.02,
                  runSpacing: screenWidth * 0.02,
                  alignment: WrapAlignment.center,
                  children: [
                    _buildControlButton(
                      'Previous',
                      _onPreviousLetter,
                      const Color(0xFF4A4E69),
                      screenWidth,
                      buttonHeight,
                    ),
                    _buildControlButton(
                      'Erase',
                      _eraseTracing,
                      const Color(0xFF4A4E69),
                      screenWidth,
                      buttonHeight,
                    ),
                    _buildControlButton(
                      'Check Trace',
                      _checkTracing,
                      Colors.green,
                      screenWidth,
                      buttonHeight,
                    ),
                    _buildControlButton(
                      'Next Letter',
                      _onNextLetter,
                      const Color(0xFF4A4E69),
                      screenWidth,
                      buttonHeight,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildControlButton(
    String text,
    VoidCallback onPressed,
    Color color,
    double screenWidth,
    double buttonHeight,
  ) {
    return SizedBox(
      height: buttonHeight,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.05),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(fontSize: screenWidth * 0.05, color: Colors.white),
        ),
      ),
    );
  }

  // Adaptive Assessment Methods (Included for completeness)
  Future<void> _initializeAdaptiveMode() async {
    if (_useAdaptiveMode) {
      try {
        await _gamificationSystem.initialize();
        // Placeholder for AdaptiveAssessmentSystem initialization
        setState(() {});
      } catch (e) {
        print('Error initializing adaptive mode: $e');
      }
    }
  }

  Future<void> _saveToAdaptiveAssessment() async {
    if (!_useAdaptiveMode) return;

    try {
      final totalQuestions = letters.length;
      final correctAnswers = _successfulTraces;

      // Placeholder for AdaptiveAssessmentSystem save result
      // await AdaptiveAssessmentSystem.saveAssessmentResult(...)

      final isPerfect = _successfulTraces == letters.length;
      final isGood = _successfulTraces >= letters.length * 0.7;

      // Placeholder for GamificationSystem XP award
      // await _gamificationSystem.awardXP(...)

      print('Adaptive assessment saved for LetterTracing game');
    } catch (e) {
      print('Error saving adaptive assessment: $e');
    }
  }

  Future<void> _saveToMemoryRetention() async {
    try {
      final retentionSystem = MemoryRetentionSystem();
      // Placeholder for MemoryRetentionSystem save completion
      /*
      await retentionSystem.saveLessonCompletion(
        nickname: widget.nickname,
        moduleName: "Letter Tracing",
        lessonType: "LetterTracing Game",
        score: _successfulTraces,
        totalQuestions: letters.length,
        passed: _successfulTraces >= letters.length * 0.7,
      );
      */
    } catch (e) {
      print('Error saving to memory retention: $e');
    }
  }
}
