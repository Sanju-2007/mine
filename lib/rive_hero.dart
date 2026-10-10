import 'dart:math';
import 'package:flutter/material.dart';

class AuraRiveHero extends StatefulWidget {
  final double onboardingProgress;
  final bool isSharing;
  final bool sosActive;
  final int connectionsCount;
  final bool isMiniGlobe;

  const AuraRiveHero({
    super.key,
    this.onboardingProgress = 0.0,
    this.isSharing = false,
    this.sosActive = false,
    this.connectionsCount = 0,
    this.isMiniGlobe = false,
  });

  @override
  State<AuraRiveHero> createState() => _AuraRiveHeroState();
}

class _AuraRiveHeroState extends State<AuraRiveHero> with SingleTickerProviderStateMixin {
  late AnimationController _rotationController;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 15),
    )..repeat();
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isMiniGlobe) {
      return AnimatedBuilder(
        animation: _rotationController,
        builder: (context, child) {
          return CustomPaint(
            painter: _HolographicGlobePainter(
              rotationProgress: _rotationController.value,
              isSharing: widget.isSharing,
              sosActive: widget.sosActive,
              onboardingProgress: widget.onboardingProgress,
              isMiniGlobe: true,
            ),
          );
        },
      );
    }

    return Container(
      width: double.infinity,
      height: 300,
      decoration: BoxDecoration(
        color: const Color(0xFF121824).withOpacity(0.3),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF1E2638),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 20,
            offset: const Offset(0, 8),
          )
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: AnimatedBuilder(
          animation: _rotationController,
          builder: (context, child) {
            return Stack(
              alignment: Alignment.center,
              children: [
                // 3D holographic globe graphics layer
                Positioned.fill(
                  child: CustomPaint(
                    painter: _HolographicGlobePainter(
                      rotationProgress: _rotationController.value,
                      isSharing: widget.isSharing,
                      sosActive: widget.sosActive,
                      onboardingProgress: widget.onboardingProgress,
                      isMiniGlobe: false,
                    ),
                  ),
                ),
                
                // Ambient safety aura glow
                IgnorePointer(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 600),
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: widget.sosActive
                            ? [const Color(0xFFFF3B30).withOpacity(0.1), Colors.transparent]
                            : widget.isSharing
                                ? [const Color(0xFF00F2FE).withOpacity(0.08), Colors.transparent]
                                : [Colors.transparent, Colors.transparent],
                        radius: 0.7,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// 3D holographic wireframe globe renderer with latitude, longitude, and active location beacons
class _HolographicGlobePainter extends CustomPainter {
  final double rotationProgress;
  final bool isSharing;
  final bool sosActive;
  final double onboardingProgress;
  final bool isMiniGlobe;

  _HolographicGlobePainter({
    required this.rotationProgress,
    required this.isSharing,
    required this.sosActive,
    required this.onboardingProgress,
    required this.isMiniGlobe,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;
    
    // Scale radius based on container size dynamically
    final double baseRadius = (min(size.width, size.height) / 2) * 0.6;
    final double radius = baseRadius + (onboardingProgress * 0.15 * (baseRadius / 90.0));
    
    final double scale = baseRadius / 90.0;
    
    // Tilted axis rotation variables
    final double rotationAngle = rotationProgress * 2.0 * pi;
    const double tiltAngle = 22.0 * pi / 180.0; // Tilted axis
    
    // Projections configuration
    const double cameraDistance = 300.0;
    final double projectionScale = radius * 1.55;

    // Helper functions for 3D rotations & projections
    Offset project(double x, double y, double z) {
      // 1. Rotate around Y-axis (Spinning)
      double x1 = x * cos(rotationAngle) - z * sin(rotationAngle);
      double z1 = x * sin(rotationAngle) + z * cos(rotationAngle);
      
      // 2. Rotate around X-axis (Tilt)
      double y2 = y * cos(tiltAngle) - z1 * sin(tiltAngle);
      double z2 = y * sin(tiltAngle) + z1 * cos(tiltAngle);
      
      // 3. Perspective Projection equations
      double screenX = centerX + x1 * projectionScale / (cameraDistance - z2);
      double screenY = centerY + y2 * projectionScale / (cameraDistance - z2);
      
      return Offset(screenX, screenY);
    }

    double getDepth(double x, double y, double z) {
      double z1 = x * sin(rotationAngle) + z * cos(rotationAngle);
      return y * sin(tiltAngle) + z1 * cos(tiltAngle); // z-depth (positive means closer to screen)
    }

    // Paint systems
    final Color glowColor = sosActive 
        ? const Color(0xFFFF3B30) 
        : isSharing 
            ? const Color(0xFF00F2FE) 
            : const Color(0xFF4FACFE);

    final globeOutline = Paint()
      ..color = glowColor.withOpacity(0.08)
      ..strokeWidth = 1.0 * scale
      ..style = PaintingStyle.stroke;

    // Draw solid outer rim circle representing atmosphere glow
    canvas.drawCircle(Offset(centerX, centerY), radius + 8 * scale, globeOutline);

    // --- 1. HUD BACKGROUND LAYER ---
    if (!isMiniGlobe) {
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
      canvas.drawPath(Path()..moveTo(size.width - hudOffset, hudOffset + hudLen)..lineTo(size.width - hudOffset,
      hudOffset)..lineTo(size.width - hudOffset - hudLen, hudOffset), hudPaint);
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
      final double sweepAngle = rotationProgress * 2.0 * pi;
      final sweepPaint = Paint()
        ..shader = SweepGradient(
          center: Alignment.center,
          colors: [glowColor.withOpacity(0.12), Colors.transparent],
          transform: GradientRotation(sweepAngle),
        ).createShader(Rect.fromCircle(center: Offset(centerX, centerY), radius: radius + 26));
      
      canvas.drawCircle(Offset(centerX, centerY), radius + 26, sweepPaint);
    }

    // --- 2. 3D GLOBE LATITUDE/LONGITUDE GRID ---
    // Draw Parallels (Latitudes)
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
          ..strokeWidth = strokeWidth * scale
          ..style = PaintingStyle.stroke;

        canvas.drawLine(p1, p2, segmentPaint);
      }
    }

    // Draw Meridians (Longitudes)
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
          ..strokeWidth = strokeWidth * scale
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
          double size = ((depthFactor * 1.8) + 0.4) * scale;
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
        
        // Rotate around Z axis by tiltX (roll)
        double x1 = x * cos(tiltX) - y * sin(tiltX);
        double y1 = x * sin(tiltX) + y * cos(tiltX);
        
        // Rotate around Y axis by tiltY (yaw)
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

      // Draw the orbit ring line segments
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
      
      // Draw animated data packets flowing on this orbit
      double packetPosition = (rotationProgress * speedMultiplier) % 1.0;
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
          
        // Trail dots
        for (int i = 1; i <= 4; i++) {
          double trailAngle = packetAngle - (i * 0.06);
          Offset trailPos = getOrbit3DPoint(trailAngle);
          canvas.drawCircle(trailPos, (3.5 - i * 0.6) * depthFactor * 0.8, Paint()
            ..color = glowColor.withOpacity(depthFactor * (0.8 - i * 0.2))
            ..style = PaintingStyle.fill);
        }
      }
    }

    if (!isMiniGlobe) {
      drawOrbit(radius * 1.25, 30.0 * pi / 180.0, 45.0 * pi / 180.0, 1.1);
      drawOrbit(radius * 1.15, -45.0 * pi / 180.0, -30.0 * pi / 180.0, -0.8);
    }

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
      
      // Moving pulse packet along the arch
      double tPulse = (rotationProgress * 1.3) % 1.0;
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

    if (!isMiniGlobe && beacons.length >= 3) {
      draw3DArch(beacon3D[0], beacon3D[1], 24.0);
      draw3DArch(beacon3D[1], beacon3D[2], 24.0);
      draw3DArch(beacon3D[2], beacon3D[0], 24.0);
    }

    // Render the physical 3D beacon pins
    for (int i = 0; i < beacons.length; i++) {
      final p = beacon3D[i];
      final depth = getDepth(p[0], p[1], p[2]);
      if (depth < -25.0) continue;
      
      final basePos = project(p[0], p[1], p[2]);
      double depthFactor = ((depth + radius) / (radius * 2)).clamp(0.0, 1.0);
      
      Color beaconColor = sosActive 
          ? const Color(0xFFFF3B30) 
          : isSharing 
              ? const Color(0xFF00F2FE) 
              : const Color(0xFF4FACFE);

      if (isMiniGlobe) {
        // Simple pulsing dot at base position for mini globe
        canvas.drawCircle(basePos, 2.0 * depthFactor, Paint()
          ..color = beaconColor.withOpacity(depthFactor)
          ..style = PaintingStyle.fill);
        continue;
      }
      
      double len = sqrt(p[0]*p[0] + p[1]*p[1] + p[2]*p[2]);
      double nx = p[0] / len;
      double ny = p[1] / len;
      double nz = p[2] / len;
      
      double pinHeight = 16.0;
      double px = p[0] + nx * pinHeight;
      double py = p[1] + ny * pinHeight;
      double pz = p[2] + nz * pinHeight;
      final topPos = project(px, py, pz);
      
      // Pin stem
      canvas.drawLine(basePos, topPos, Paint()
        ..color = glowColor.withOpacity(0.45 * depthFactor)
        ..strokeWidth = 1.0 * depthFactor);
        
      // Pulsing node ring
      double pulseVal = (DateTime.now().millisecondsSinceEpoch % 1600) / 1600.0;
      canvas.drawCircle(topPos, 3.5 + (pulseVal * 8.0), Paint()
        ..color = beaconColor.withOpacity(0.28 * (1.0 - pulseVal) * depthFactor)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0);
        
      // Core dot
      canvas.drawCircle(topPos, 3.0 * depthFactor, Paint()
        ..color = beaconColor.withOpacity(depthFactor)
        ..style = PaintingStyle.fill);
      canvas.drawCircle(topPos, 1.2 * depthFactor, Paint()
        ..color = Colors.white.withOpacity(depthFactor)
        ..style = PaintingStyle.fill);
        
      // Badge initials text overlay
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
      
      // Badge background (Semi-transparent dark slate)
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, by, badgeW, badgeH),
          const Radius.circular(4),
        ),
        Paint()
          ..color = const Color(0xFF0D121F).withOpacity(0.65 * depthFactor)
          ..style = PaintingStyle.fill,
      );
      // Badge border
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, by, badgeW, badgeH),
          const Radius.circular(4),
        ),
        Paint()
          ..color = beaconColor.withOpacity(0.25 * depthFactor)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      // Initials Text
      textPainter.paint(canvas, Offset(bx + 4, by + 2));
    }
  }

  @override
  bool shouldRepaint(covariant _HolographicGlobePainter oldDelegate) {
    return oldDelegate.rotationProgress != rotationProgress ||
        oldDelegate.isSharing != isSharing ||
        oldDelegate.sosActive != sosActive ||
        oldDelegate.onboardingProgress != onboardingProgress ||
        oldDelegate.isMiniGlobe != isMiniGlobe;
  }
}
