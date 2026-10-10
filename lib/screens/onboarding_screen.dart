import 'package:flutter/material.dart';
import '../rive_hero.dart';
import '../widgets/route_transition.dart';
import 'phone_auth_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentStep = 0;

  final List<Map<String, String>> _steps = [
    {
      "title": "Welcome to Aura",
      "subtitle": "A privacy-first live location-sharing platform built for your most trusted circles."
    },
    {
      "title": "Always Voluntary",
      "subtitle": "You decide when, where, and with which specific rooms you share. No covert tracking, no public links."
    },
    {
      "title": "Real-time Freshness",
      "subtitle": "Displays accurate location status and battery info. Stale or paused states are clearly marked for honesty."
    },
    {
      "title": "Instant SOS Safety",
      "subtitle": "A dedicated emergency system that alerts your groups immediately, bypassing silent modes in times of need."
    }
  ];

  void _nextStep() {
    if (_currentStep < _steps.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    } else {
      Navigator.pushReplacement(
        context,
        AuraPageRoute(page: const PhoneAuthScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            children: [
              const SizedBox(height: 12),
              // Dynamic Rive Hero Onboarding Animation
              AuraRiveHero(
                onboardingProgress: (_currentStep / (_steps.length - 1)) * 100,
                isSharing: _currentStep >= 1,
                sosActive: _currentStep == 3,
                connectionsCount: _currentStep,
              ),
              const SizedBox(height: 32),
              
              // Slidable education cards
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  onPageChanged: (index) {
                    setState(() {
                      _currentStep = index;
                    });
                  },
                  itemCount: _steps.length,
                  itemBuilder: (context, index) {
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _steps[index]["title"]!,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _steps[index]["subtitle"]!,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: const Color(0xFF7E8B9B),
                            height: 1.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    );
                  },
                ),
              ),
              
              // Progress indicators
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _steps.length,
                  (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: _currentStep == index ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _currentStep == index
                          ? const Color(0xFF00F2FE)
                          : const Color(0xFF1E2638),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              
              // Navigation button
              ElevatedButton(
                onPressed: _nextStep,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF121824),
                  foregroundColor: const Color(0xFF00F2FE),
                  surfaceTintColor: Colors.transparent,
                  minimumSize: const Size(double.infinity, 56),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Color(0xFF1E2638), width: 1.5),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  _currentStep == _steps.length - 1 ? "GET STARTED" : "NEXT",
                  style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
