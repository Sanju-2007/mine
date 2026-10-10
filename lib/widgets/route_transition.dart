import 'package:flutter/material.dart';

class AuraPageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;

  AuraPageRoute({required this.page})
      : super(
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            // Smooth fade transition
            var fadeTween = Tween<double>(begin: 0.0, end: 1.0).chain(
              CurveTween(curve: Curves.easeInOut),
            );

            // Subtle 3D-like scale transition (scaling up slightly from 0.96 to 1.0)
            var scaleTween = Tween<double>(begin: 0.96, end: 1.0).chain(
              CurveTween(curve: Curves.easeOutCubic),
            );

            // Subtle sliding transition (shifting up slightly from Y: 20 to 0)
            var slideTween = Tween<Offset>(
              begin: const Offset(0.0, 0.04),
              end: Offset.zero,
            ).chain(
              CurveTween(curve: Curves.easeOutCubic),
            );

            return FadeTransition(
              opacity: animation.drive(fadeTween),
              child: ScaleTransition(
                scale: animation.drive(scaleTween),
                child: SlideTransition(
                  position: animation.drive(slideTween),
                  child: child,
                ),
              ),
            );
          },
          transitionDuration: const Duration(milliseconds: 500),
          reverseTransitionDuration: const Duration(milliseconds: 400),
        );
}
