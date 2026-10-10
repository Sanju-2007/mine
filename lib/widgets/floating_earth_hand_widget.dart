import 'dart:math';
import 'package:flutter/material.dart';

/// A premium, interactive widget displaying a stylized right hand cupping an open palm,
/// with a 3D rotating holographic Earth floating gracefully above the palm.
class FloatingEarthHandWidget extends StatefulWidget {
  final double height;
  final String? statusText;
  final Color glowColor;
  final VoidCallback? onTap;

  const FloatingEarthHandWidget({
    super.key,
    this.height = 220,
    this.statusText,
    this.glowColor = const Color(0xFF00F2FE),
    this.onTap,
  });

  @override
  State<FloatingEarthHandWidget> createState() => _FloatingEarthHandWidgetState();
}

class _FloatingEarthHandWidgetState extends State<FloatingEarthHandWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  double _manualRotationOffset = 0.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onHorizontalDragUpdate: (details) {
        setState(() {
          _manualRotationOffset += details.delta.dx * 0.008;
        });
      },
      child: Container(
        height: widget.height,
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0A0D14),
              Color(0xFF121824),
            ],
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final double animationProgress =
                  (_controller.value + _manualRotationOffset) % 1.0;
              return Stack(
                alignment: Alignment.center,
                children: [
                  // 1. Background Grid & Particles
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BackgroundGridPainter(
                        glowColor: widget.glowColor,
                        progress: animationProgress,
                      ),
                    ),
                  ),

                  // 2. Right Hand & Floating 3D Earth
                  Positioned.fill(
                    child: CustomPaint(
                      painter: RightHandFloatingEarthPainter(
                        progress: animationProgress,
                        glowColor: widget.glowColor,
                      ),
                    ),
                  ),

                  // 3. Status Badge floating near Earth
                  if (widget.statusText != null)
                    Positioned(
                      top: 14,
                      right: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A0D14).withOpacity(0.85),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: widget.glowColor.withOpacity(0.4)),
                          boxShadow: [
                            BoxShadow(
                              color: widget.glowColor.withOpacity(0.2),
                              blurRadius: 10,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: widget.glowColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              widget.statusText!,
                              style: TextStyle(
                                color: widget.glowColor,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Custom painter for background tactical mesh grid & rising energy sparks
class _BackgroundGridPainter extends CustomPainter {
  final Color glowColor;
  final double progress;

  _BackgroundGridPainter({required this.glowColor, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = glowColor.withOpacity(0.04)
      ..strokeWidth = 0.8;

    // Tactical subtle grid
    const double step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Rising energy particles
    final random = Random(101);
    final particlePaint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < 20; i++) {
      final double startX = random.nextDouble() * size.width;
      final double startY = size.height;
      final double speed = 0.4 + random.nextDouble() * 0.6;
      final double pY = (startY - ((progress * speed * size.height + i * 15) % size.height));
      final double pX = startX + sin(progress * 2 * pi + i) * 12;
      final double radius = 1.0 + random.nextDouble() * 1.5;
      final double alpha = (1.0 - (pY / size.height)).clamp(0.0, 0.8) * 0.5;

      particlePaint.color = glowColor.withOpacity(alpha);
      canvas.drawCircle(Offset(pX, pY), radius, particlePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _BackgroundGridPainter oldDelegate) => true;
}

/// Master Painter for the Floating 3D Earth (without hand)
class RightHandFloatingEarthPainter extends CustomPainter {
  final double progress;
  final Color glowColor;

  RightHandFloatingEarthPainter({
    required this.progress,
    required this.glowColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;
    final double radius = min(size.width, size.height) * 0.32;
    
    // Tilted axis rotation variables
    final double rotationAngle = progress * 2.0 * pi;
    const double tiltAngle = 22.0 * pi / 180.0; // Tilted axis
    
    // Projections configuration
    const double cameraDistance = 300.0;
    final double projectionScale = radius * 1.55;

    // Helper functions for 3D rotations & projections
    Offset project(double x, double y, double z) {
      double x1 = x * cos(rotationAngle) - z * sin(rotationAngle);
      double z1 = x * sin(rotationAngle) + z * cos(rotationAngle);
      
      double y2 = y * cos(tiltAngle) - z1 * sin(tiltAngle);
      double z2 = y * sin(tiltAngle) + z1 * cos(tiltAngle);
      
      double screenX = centerX + x1 * projectionScale / (cameraDistance - z2);
      double screenY = centerY + y2 * projectionScale / (cameraDistance - z2);
      
      return Offset(screenX, screenY);
    }

    double getDepth(double x, double y, double z) {
      double x1 = x * cos(rotationAngle) - z * sin(rotationAngle);
      double z1 = x * sin(rotationAngle) + z * cos(rotationAngle);
      return y * sin(tiltAngle) + z1 * cos(tiltAngle);
    }

    final globeOutline = Paint()
      ..color = glowColor.withOpacity(0.08)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    // Draw solid outer rim circle representing atmosphere glow
    canvas.drawCircle(Offset(centerX, centerY), radius + 8, globeOutline);

    // --- 1. HUD BACKGROUND LAYER ---
    // Corner brackets
    final hudPaint = Paint()
      ..color = glowColor.withOpacity(0.15)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    
    const double hudOffset = 16.0;
    const double hudLen = 12.0;
    
    // Top Left
    canvas.drawPath(Path()..moveTo(hudOffset, hudOffset + hudLen)..lineTo(hudOffset, hudOffset)..lineTo(hudOffset + hudLen, hudOffset), hudPaint);
    // Top Right
    canvas.drawPath(Path()..moveTo(size.width - hudOffset, hudOffset + hudLen)..lineTo(size.width - hudOffset, hudOffset)..lineTo(size.width - hudOffset - hudLen, hudOffset), hudPaint);
    // Bottom Left
    canvas.drawPath(Path()..moveTo(hudOffset, size.height - hudOffset - hudLen)..lineTo(hudOffset, size.height - hudOffset)..lineTo(hudOffset + hudLen, size.height - hudOffset), hudPaint);
    // Bottom Right
    canvas.drawPath(Path()..moveTo(size.width - hudOffset, size.height - hudOffset - hudLen)..lineTo(size.width - hudOffset, size.height - hudOffset)..lineTo(size.width - hudOffset - hudLen, size.height - hudOffset), hudPaint);

    // Compass / Radar sweep dial ring
    final compassPaint = Paint()
      ..color = glowColor.withOpacity(0.06)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(Offset(centerX, centerY), radius + 26, compassPaint);
    
    // Draw tick marks around the compass ring
    final tickPaint = Paint()
      ..color = glowColor.withOpacity(0.18)
      ..strokeWidth = 1.0;
    for (int i = 0; i < 360; i += 30) {
      double angle = i * pi / 180.0;
      double startR = radius + 23;
      double endR = radius + 29;
      if (i % 90 == 0) {
        endR = radius + 33; // major ticks
        
        // Draw N/S/E/W indicators
        String label = "";
        if (i == 0) label = "E";
        else if (i == 90) label = "S";
        else if (i == 180) label = "W";
        else if (i == 270) label = "N";
        
        final textPainter = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              color: glowColor.withOpacity(0.35),
              fontSize: 9,
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        textPainter.paint(
          canvas,
          Offset(
            centerX + cos(angle) * (radius + 40) - textPainter.width / 2,
            centerY + sin(angle) * (radius + 40) - textPainter.height / 2,
          ),
        );
      }
      canvas.drawLine(
        Offset(centerX + cos(angle) * startR, centerY + sin(angle) * startR),
        Offset(centerX + cos(angle) * endR, centerY + sin(angle) * endR),
        tickPaint,
      );
    }

    // Rotating Radar Sweep
    final double sweepAngle = progress * 2.0 * pi;
    final sweepPaint = Paint()
      ..shader = SweepGradient(
        center: Alignment.center,
        colors: [glowColor.withOpacity(0.12), Colors.transparent],
        transform: GradientRotation(sweepAngle),
      ).createShader(Rect.fromCircle(center: Offset(centerX, centerY), radius: radius + 26));
    
    canvas.drawCircle(Offset(centerX, centerY), radius + 26, sweepPaint);

    // --- 2. 3D GLOBE LATITUDE/LONGITUDE GRID ---
    const int latitudeLines = 6;
    for (int i = 1; i < latitudeLines; i++) {
      double latAngle = -pi / 2.0 + (i * pi / latitudeLines);
      double latRadius = radius * cos(latAngle);
      double yVal = radius * sin(latAngle);

      const int steps = 40;
      for (int step = 0; step < steps; step++) {
        double lon1 = step * 2.0 * pi / steps;
        double lon2 = (step + 1) * 2.0 * pi / steps;

        double x1 = latRadius * cos(lon1);
        double z1 = latRadius * sin(lon1);
        double x2 = latRadius * cos(lon2);
        double z2 = latRadius * sin(lon2);

        Offset p1 = project(x1, yVal, z1);
        Offset p2 = project(x2, yVal, z2);

        double avgDepth = (getDepth(x1, yVal, z1) + getDepth(x2, yVal, z2)) / 2;
        double depthFactor = ((avgDepth + radius) / (radius * 2)).clamp(0.0, 1.0);
        double opacity = (depthFactor * 0.18) + 0.02;
        double strokeWidth = (depthFactor * 0.9) + 0.3;

        final segmentPaint = Paint()
          ..color = glowColor.withOpacity(opacity)
          ..strokeWidth = strokeWidth
          ..style = PaintingStyle.stroke;

        canvas.drawLine(p1, p2, segmentPaint);
      }
    }

    const int longitudeLines = 10;
    for (int i = 0; i < longitudeLines; i++) {
      double lonAngle = i * pi / longitudeLines;

      const int steps = 30;
      for (int step = 0; step < steps; step++) {
        double lat1 = -pi / 2.0 + (step * pi / steps);
        double lat2 = -pi / 2.0 + ((step + 1) * pi / steps);

        double x1 = radius * cos(lat1) * cos(lonAngle);
        double z1 = radius * cos(lat1) * sin(lonAngle);
        double y1 = radius * sin(lat1);

        double x2 = radius * cos(lat2) * cos(lonAngle);
        double z2 = radius * cos(lat2) * sin(lonAngle);
        double y2 = radius * sin(lat2);

        Offset p1 = project(x1, y1, z1);
        Offset p2 = project(x2, y2, z2);

        double avgDepth = (getDepth(x1, y1, z1) + getDepth(x2, y2, z2)) / 2;
        double depthFactor = ((avgDepth + radius) / (radius * 2)).clamp(0.0, 1.0);
        double opacity = (depthFactor * 0.18) + 0.02;
        double strokeWidth = (depthFactor * 0.9) + 0.3;

        final segmentPaint = Paint()
          ..color = glowColor.withOpacity(opacity)
          ..strokeWidth = strokeWidth
          ..style = PaintingStyle.stroke;

        canvas.drawLine(p1, p2, segmentPaint);
      }
    }

    // --- 3. DOTTED GLOBE MATRIX GRID ---
    final dotPaint = Paint()..style = PaintingStyle.fill;
    const int dotLatSteps = 8;
    const int dotLonSteps = 16;
    for (int i = 1; i < dotLatSteps; i++) {
      double lat = -pi / 2.0 + (i * pi / dotLatSteps);
      for (int j = 0; j < dotLonSteps; j++) {
        double lon = j * 2.0 * pi / dotLonSteps;
        
        double x = radius * cos(lat) * cos(lon);
        double y = radius * sin(lat);
        double z = radius * cos(lat) * sin(lon);
        
        double depth = getDepth(x, y, z);
        if (depth >= -15.0) {
          Offset pos = project(x, y, z);
          double depthFactor = ((depth + radius) / (radius * 2)).clamp(0.0, 1.0);
          double size = (depthFactor * 1.8) + 0.4;
          double opacity = (depthFactor * 0.35) + 0.05;
          
          dotPaint.color = glowColor.withOpacity(opacity);
          canvas.drawCircle(pos, size, dotPaint);
        }
      }
    }

    // --- 4. TILTED HIGH-TECH ORBITAL RINGS ---
    void drawOrbit(double orbitRadius, double tiltX, double tiltY, double speedMultiplier) {
      Offset getOrbit3DPoint(double angle) {
        double x = orbitRadius * cos(angle);
        double z = orbitRadius * sin(angle);
        double y = 0.0;
        
        double x1 = x * cos(tiltX) - y * sin(tiltX);
        double y1 = x * sin(tiltX) + y * cos(tiltX);
        
        double x2 = x1 * cos(tiltY) - z * sin(tiltY);
        double z2 = x1 * sin(tiltY) + z * cos(tiltY);
        
        return project(x2, y1, z2);
      }
      
      double getOrbitDepth(double angle) {
        double x = orbitRadius * cos(angle);
        double z = orbitRadius * sin(angle);
        double y = 0.0;
        
        double x1 = x * cos(tiltX) - y * sin(tiltX);
        double y1 = x * sin(tiltX) + y * cos(tiltX);
        
        double x2 = x1 * cos(tiltY) - z * sin(tiltY);
        double z2 = x1 * sin(tiltY) + z * cos(tiltY);
        
        return getDepth(x2, y1, z2);
      }

      const int orbitSteps = 60;
      for (int step = 0; step < orbitSteps; step++) {
        double a1 = step * 2.0 * pi / orbitSteps;
        double a2 = (step + 1) * 2.0 * pi / orbitSteps;
        
        Offset p1 = getOrbit3DPoint(a1);
        Offset p2 = getOrbit3DPoint(a2);
        
        double depth = (getOrbitDepth(a1) + getOrbitDepth(a2)) / 2;
        double depthFactor = ((depth + orbitRadius) / (orbitRadius * 2)).clamp(0.0, 1.0);
        
        final orbitLinePaint = Paint()
          ..color = glowColor.withOpacity((depthFactor * 0.12) + 0.02)
          ..strokeWidth = (depthFactor * 1.0) + 0.3
          ..style = PaintingStyle.stroke;
          
        canvas.drawLine(p1, p2, orbitLinePaint);
      }
      
      double packetPosition = (progress * speedMultiplier) % 1.0;
      double packetAngle = packetPosition * 2.0 * pi;
      
      Offset packetPos = getOrbit3DPoint(packetAngle);
      double packetDepth = getOrbitDepth(packetAngle);
      double depthFactor = ((packetDepth + orbitRadius) / (orbitRadius * 2)).clamp(0.0, 1.0);
      
      if (packetDepth >= -30.0) {
        final packetPaint = Paint()
          ..color = glowColor.withOpacity(depthFactor)
          ..style = PaintingStyle.fill;
          
        canvas.drawCircle(packetPos, 3.5 * depthFactor, packetPaint);
        canvas.drawCircle(packetPos, 7.5 * depthFactor, Paint()
          ..color = glowColor.withOpacity(0.25 * depthFactor)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0);
          
        for (int i = 1; i <= 4; i++) {
          double trailAngle = packetAngle - (i * 0.06);
          Offset trailPos = getOrbit3DPoint(trailAngle);
          canvas.drawCircle(trailPos, (3.5 - i * 0.6) * depthFactor * 0.8, Paint()
            ..color = glowColor.withOpacity(depthFactor * (0.8 - i * 0.2))
            ..style = PaintingStyle.fill);
        }
      }
    }

    drawOrbit(radius * 1.25, 30.0 * pi / 180.0, 45.0 * pi / 180.0, 1.1);
    drawOrbit(radius * 1.15, -45.0 * pi / 180.0, -30.0 * pi / 180.0, -0.8);

    // --- 5. 3D CURVED NETWORK ARCHES & BEACONS ---
    final List<Map<String, dynamic>> beacons = [
      {"name": "Aisha Rahman", "lat": 0.3, "lon": 0.5},
      {"name": "Carlos Gomez", "lat": -0.4, "lon": 2.2},
      {"name": "Sarah Miller", "lat": 0.6, "lon": -1.2},
    ];

    final List<List<double>> beacon3D = [];
    for (var beacon in beacons) {
      double lat = beacon["lat"];
      double lon = beacon["lon"];
      double x = radius * cos(lat) * cos(lon);
      double z = radius * cos(lat) * sin(lon);
      double y = radius * sin(lat);
      beacon3D.add([x, y, z]);
    }

    void draw3DArch(List<double> p1, List<double> p2, double archHeightVal) {
      const int segments = 20;
      
      double mx = (p1[0] + p2[0]) / 2;
      double my = (p1[1] + p2[1]) / 2;
      double mz = (p1[2] + p2[2]) / 2;
      double mLength = sqrt(mx*mx + my*my + mz*mz);
      
      double nx = mx / mLength;
      double ny = my / mLength;
      double nz = mz / mLength;
      
      List<Offset> points = [];
      List<double> depths = [];
      for (int step = 0; step <= segments; step++) {
        double t = step / segments;
        
        double lx = p1[0] * (1 - t) + p2[0] * t;
        double ly = p1[1] * (1 - t) + p2[1] * t;
        double lz = p1[2] * (1 - t) + p2[2] * t;
        
        double h = sin(t * pi) * archHeightVal;
        double ax = lx + nx * h;
        double ay = ly + ny * h;
        double az = lz + nz * h;
        
        points.add(project(ax, ay, az));
        depths.add(getDepth(ax, ay, az));
      }
      
      for (int i = 0; i < segments; i++) {
        double depth = (depths[i] + depths[i+1]) / 2;
        if (depth < -20.0) continue;
        
        double depthFactor = ((depth + radius) / (radius * 2)).clamp(0.0, 1.0);
        
        final archPaint = Paint()
          ..color = glowColor.withOpacity(depthFactor * 0.28)
          ..strokeWidth = depthFactor * 1.3
          ..style = PaintingStyle.stroke;
          
        canvas.drawLine(points[i], points[i+1], archPaint);
      }
      
      double tPulse = (progress * 1.3) % 1.0;
      int pulseIdx = (tPulse * segments).floor().clamp(0, segments - 1);
      double depthPulse = depths[pulseIdx];
      
      if (depthPulse >= -20.0) {
        double depthFactor = ((depthPulse + radius) / (radius * 2)).clamp(0.0, 1.0);
        canvas.drawCircle(points[pulseIdx], 2.5 * depthFactor, Paint()
          ..color = Colors.white.withOpacity(depthFactor)
          ..style = PaintingStyle.fill);
        canvas.drawCircle(points[pulseIdx], 5.0 * depthFactor, Paint()
          ..color = glowColor.withOpacity(0.35 * depthFactor)
          ..style = PaintingStyle.fill);
      }
    }

    if (beacons.length >= 3) {
      draw3DArch(beacon3D[0], beacon3D[1], 24.0);
      draw3DArch(beacon3D[1], beacon3D[2], 24.0);
      draw3DArch(beacon3D[2], beacon3D[0], 24.0);
    }

    for (int i = 0; i < beacons.length; i++) {
      final p = beacon3D[i];
      final depth = getDepth(p[0], p[1], p[2]);
      if (depth < -25.0) continue;
      
      final basePos = project(p[0], p[1], p[2]);
      
      double len = sqrt(p[0]*p[0] + p[1]*p[1] + p[2]*p[2]);
      double nx = p[0] / len;
      double ny = p[1] / len;
      double nz = p[2] / len;
      
      double pinHeight = 16.0;
      double px = p[0] + nx * pinHeight;
      double py = p[1] + ny * pinHeight;
      double pz = p[2] + nz * pinHeight;
      final topPos = project(px, py, pz);
      
      double depthFactor = ((depth + radius) / (radius * 2)).clamp(0.0, 1.0);
      
      canvas.drawLine(basePos, topPos, Paint()
        ..color = glowColor.withOpacity(0.45 * depthFactor)
        ..strokeWidth = 1.0 * depthFactor);
        
      double pulseVal = (DateTime.now().millisecondsSinceEpoch % 1600) / 1600.0;
      canvas.drawCircle(topPos, 3.5 + (pulseVal * 8.0), Paint()
        ..color = glowColor.withOpacity(0.28 * (1.0 - pulseVal) * depthFactor)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0);
        
      canvas.drawCircle(topPos, 3.0 * depthFactor, Paint()
        ..color = glowColor.withOpacity(depthFactor)
        ..style = PaintingStyle.fill);
      canvas.drawCircle(topPos, 1.2 * depthFactor, Paint()
        ..color = Colors.white.withOpacity(depthFactor)
        ..style = PaintingStyle.fill);
        
      final String name = beacons[i]["name"] as String;
      final String initials = name.split(' ').map((e) => e[0]).join('');
      
      final textPainter = TextPainter(
        text: TextSpan(
          text: initials,
          style: TextStyle(
            color: Colors.white.withOpacity(0.95 * depthFactor),
            fontSize: 7.5,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      
      double badgeW = textPainter.width + 8;
      double badgeH = textPainter.height + 4;
      double bx = topPos.dx + 6;
      double by = topPos.dy - badgeH / 2;
      
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, by, badgeW, badgeH),
          const Radius.circular(4),
        ),
        Paint()
          ..color = const Color(0xFF0D121F).withOpacity(0.65 * depthFactor)
          ..style = PaintingStyle.fill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, by, badgeW, badgeH),
          const Radius.circular(4),
        ),
        Paint()
          ..color = glowColor.withOpacity(0.25 * depthFactor)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      textPainter.paint(canvas, Offset(bx + 4, by + 2));
    }
  }

  @override
  bool shouldRepaint(covariant RightHandFloatingEarthPainter oldDelegate) => true;
}
