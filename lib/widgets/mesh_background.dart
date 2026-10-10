import 'dart:math';
import 'package:flutter/material.dart';

class AuraMeshBackground extends StatefulWidget {
  final Widget child;

  const AuraMeshBackground({super.key, required this.child});

  @override
  State<AuraMeshBackground> createState() => _AuraMeshBackgroundState();
}

class _AuraMeshBackgroundState extends State<AuraMeshBackground> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<_FloatingOrb> _orbs = [];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();

    // 1. Ambient colorful gradient backing pools (Aura colors)
    _orbs.addAll([
      _FloatingOrb(
        color: const Color(0xFF4FACFE).withOpacity(0.18), // Electric Cyan
        radius: 280,
        speed: 0.5,
        angle: 0.0,
      ),
      _FloatingOrb(
        color: const Color(0xFF7B2CBF).withOpacity(0.15), // Deep Purple
        radius: 320,
        speed: 0.4,
        angle: 2.0 * pi / 3.0,
      ),
      _FloatingOrb(
        color: const Color(0xFF00F2FE).withOpacity(0.10), // Neon Teal
        radius: 240,
        speed: 0.3,
        angle: 4.0 * pi / 3.0,
      ),
    ]);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Stack(
          children: [
            // Black space base canvas
            Container(color: const Color(0xFF070A10)),
            
            // Render ambient blending orbs & location tracking sonar radar
            Positioned.fill(
              child: CustomPaint(
                painter: _MeshGradientPainter(
                  orbs: _orbs,
                  progress: _controller.value,
                  glowColor: const Color(0xFF00F2FE),
                ),
              ),
            ),
            
            // Readability tint filter
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF070A10).withOpacity(0.4),
                ),
              ),
            ),
            
            // App content
            Positioned.fill(child: widget.child),
          ],
        );
      },
    );
  }
}

class _FloatingOrb {
  final Color color;
  final double radius;
  final double speed;
  double angle;
  double x = 0.0;
  double y = 0.0;

  _FloatingOrb({
    required this.color,
    required this.radius,
    required this.speed,
    required this.angle,
  });

  void update(Size size, double progress) {
    angle += 0.001 * speed;
    final centerX = size.width / 2;
    final centerY = size.height / 2;
    x = centerX + cos(angle * 1.2) * (size.width * 0.3);
    y = centerY + sin(angle * 0.8) * (size.height * 0.3);
  }
}

class _MeshGradientPainter extends CustomPainter {
  final List<_FloatingOrb> orbs;
  final double progress;
  final Color glowColor;

  _MeshGradientPainter({
    required this.orbs,
    required this.progress,
    required this.glowColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    // 1. Draw organic colored background orbs
    for (var orb in orbs) {
      orb.update(size, progress);
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [orb.color, Colors.transparent],
          stops: const [0.0, 1.0],
        ).createShader(
          Rect.fromCircle(center: Offset(orb.x, orb.y), radius: orb.radius),
        );
      canvas.drawCircle(Offset(orb.x, orb.y), orb.radius, paint);
    }

    // 2. Draw tactical coordinate line grid
    final gridPaint = Paint()
      ..color = glowColor.withOpacity(0.04)
      ..strokeWidth = 0.8;
    
    const double gridStep = 44.0;
    for (double x = 0.0; x < size.width; x += gridStep) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0.0; y < size.height; y += gridStep) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // 3. Set up 4 Location Beacons drifting in bounds
    final random = Random(88); // fixed seed
    final List<Offset> beaconPositions = [];
    final List<String> beaconLabels = [];
    
    // Beacon 0: "YOU" near center
    // Beacon 1: Near top-right
    // Beacon 2: Near bottom-right
    // Beacon 3: Near top-left
    final List<Offset> startPositions = [
      Offset(size.width * 0.35, size.height * 0.45),
      Offset(size.width * 0.78, size.height * 0.25),
      Offset(size.width * 0.82, size.height * 0.78),
      Offset(size.width * 0.20, size.height * 0.20),
    ];

    for (int i = 0; i < startPositions.length; i++) {
      double startX = startPositions[i].dx;
      double startY = startPositions[i].dy;
      double range = 25.0; // drift range
      double speedAngle = progress * 2.0 * pi + i;
      
      // Calculate smooth orbiting drift
      double cx = startX + cos(speedAngle) * range;
      double cy = startY + sin(speedAngle * 1.3) * range;
      
      beaconPositions.add(Offset(cx, cy));
      
      double lat = i == 0 ? 37.7749 : 37.75 + random.nextDouble() * 0.05;
      double lon = i == 0 ? -122.4194 : -122.45 + random.nextDouble() * 0.05;
      String name = i == 0 ? "YOU" : "LOC ${i + 1}";
      beaconLabels.add("$name (${lat.toStringAsFixed(3)}, ${lon.toStringAsFixed(3)})");
    }

    // 4. Draw Radar Waves (sonar ripples) from each beacon
    for (int b = 0; b < beaconPositions.length; b++) {
      final pos = beaconPositions[b];
      Color beaconColor = b == 0 ? glowColor : const Color(0xFF7B2CBF);
      
      // 3 expanding sonar waves
      for (int w = 0; w < 3; w++) {
        double waveProgress = (progress + w / 3.0) % 1.0;
        double waveRadius = waveProgress * 120.0;
        double waveOpacity = (1.0 - waveProgress) * 0.22;
        
        canvas.drawCircle(
          pos, 
          waveRadius, 
          Paint()
            ..color = beaconColor.withOpacity(waveOpacity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0
        );
      }
    }

    // 5. Draw dashed network links connecting member nodes
    final List<List<int>> links = [
      [0, 1], [0, 2], [0, 3], [1, 2]
    ];
    
    for (var link in links) {
      final pA = beaconPositions[link[0]];
      final pB = beaconPositions[link[1]];
      
      // Dashed link lines
      final dashPaint = Paint()
        ..color = glowColor.withOpacity(0.20)
        ..strokeWidth = 1.0
        ..style = PaintingStyle.stroke;
      
      _drawDashedLine(canvas, pA, pB, 6.0, 4.0, dashPaint);
      
      // Traveling digital data signal
      double tPulse = (progress * 1.5 + (link[0] + link[1]) * 0.1) % 1.0;
      double px = pA.dx + (pB.dx - pA.dx) * tPulse;
      double py = pA.dy + (pB.dy - pA.dy) * tPulse;
      
      canvas.drawCircle(Offset(px, py), 2.5, Paint()..color = glowColor.withOpacity(0.65));
    }

    // 6. Draw central sweeping tactical radar sector
    final double radarAngle = progress * 2.0 * pi;
    final radarPaint = Paint()
      ..shader = SweepGradient(
        center: Alignment.center,
        colors: [glowColor.withOpacity(0.09), Colors.transparent],
        transform: GradientRotation(radarAngle),
      ).createShader(Rect.fromCircle(center: Offset(centerX, centerY), radius: max(size.width, size.height) * 0.6));
      
    canvas.drawCircle(
      Offset(centerX, centerY), 
      max(size.width, size.height) * 0.6, 
      radarPaint
    );

    // 7. Render Beacon points & Glass initial badges
    for (int i = 0; i < beaconPositions.length; i++) {
      final pos = beaconPositions[i];
      Color beaconColor = i == 0 ? glowColor : const Color(0xFF7B2CBF);
      
      // Node core
      canvas.drawCircle(pos, 4.0, Paint()..color = beaconColor.withOpacity(0.85));
      canvas.drawCircle(pos, 1.5, Paint()..color = Colors.white);
      
      // Radar marker outer indicator
      canvas.drawCircle(
        pos, 
        8.0, 
        Paint()
          ..color = beaconColor.withOpacity(0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
      );

      // Glassmorphic tech badge label
      final textPainter = TextPainter(
        text: TextSpan(
          text: beaconLabels[i],
          style: TextStyle(
            color: Colors.white.withOpacity(0.55),
            fontSize: 7.5,
            fontWeight: FontWeight.bold,
            fontFamily: 'monospace',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      
      // Badge background (Semi-transparent black slate)
      double bw = textPainter.width + 10;
      double bh = textPainter.height + 4;
      double bx = pos.dx + 12;
      double by = pos.dy - bh / 2;
      
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh), const Radius.circular(3)),
        Paint()..color = const Color(0xFF0A0D14).withOpacity(0.55),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh), const Radius.circular(3)),
        Paint()
          ..color = beaconColor.withOpacity(0.22)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6,
      );
      
      textPainter.paint(canvas, Offset(bx + 5, by + 2));
    }
  }

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, double dashLen, double gapLen, Paint paint) {
    double dx = p2.dx - p1.dx;
    double dy = p2.dy - p1.dy;
    double len = sqrt(dx*dx + dy*dy);
    double ux = dx / len;
    double uy = dy / len;
    
    double currentLen = 0.0;
    while (currentLen < len) {
      double startX = p1.dx + ux * currentLen;
      double startY = p1.dy + uy * currentLen;
      
      double endLen = currentLen + dashLen;
      if (endLen > len) endLen = len;
      
      double endX = p1.dx + ux * endLen;
      double endY = p1.dy + uy * endLen;
      
      canvas.drawLine(Offset(startX, startY), Offset(endX, endY), paint);
      currentLen += dashLen + gapLen;
    }
  }

  @override
  bool shouldRepaint(covariant _MeshGradientPainter oldDelegate) => true;
}
