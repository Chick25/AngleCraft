class GhostTransform {
  final double offsetX;
  final double offsetY;
  final double scale;
  final double rotation;

  const GhostTransform({
    this.offsetX = 0,
    this.offsetY = 0,
    this.scale = 1,
    this.rotation = 0,
  });

  Map<String, dynamic> toMap() => {
    'offsetX': offsetX,
    'offsetY': offsetY,
    'scale': scale,
    'rotation': rotation,
  };

  factory GhostTransform.fromMap(Map<dynamic, dynamic>? map) {
    return GhostTransform(
      offsetX: (map?['offsetX'] as num?)?.toDouble() ?? 0,
      offsetY: (map?['offsetY'] as num?)?.toDouble() ?? 0,
      scale: (map?['scale'] as num?)?.toDouble() ?? 1,
      rotation: (map?['rotation'] as num?)?.toDouble() ?? 0,
    );
  }
}

class SavedAngle {
  final String id;
  final String name;
  final DateTime createdAt;
  final String photoPath;
  final String? ghostImagePath;
  final String? poseId;
  final String gridType;
  final bool isGridVisible;
  final double gridOpacity;
  final double ghostOpacity;
  final GhostTransform ghostTransform;
  final double? targetTiltDegrees;
  final bool isFavorite;
  final double zoomLevel;
  final double exposureOffset;
  final String cameraAspect;
  final String flashMode;
  final int timerSeconds;
  final String lensDirection;

  const SavedAngle({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.photoPath,
    this.ghostImagePath,
    this.poseId,
    this.gridType = 'thirds',
    this.isGridVisible = true,
    this.gridOpacity = 0.72,
    this.ghostOpacity = 0.4,
    this.ghostTransform = const GhostTransform(),
    this.targetTiltDegrees,
    this.isFavorite = false,
    this.zoomLevel = 1,
    this.exposureOffset = 0,
    this.cameraAspect = '4:3',
    this.flashMode = 'off',
    this.timerSeconds = 0,
    this.lensDirection = 'back',
  });

  SavedAngle copyWith({
    String? name,
    bool? isFavorite,
    String? photoPath,
    String? ghostImagePath,
    double? targetTiltDegrees,
    double? zoomLevel,
    double? exposureOffset,
    String? cameraAspect,
    String? flashMode,
    int? timerSeconds,
    String? lensDirection,
  }) {
    return SavedAngle(
      id: id,
      name: name ?? this.name,
      createdAt: createdAt,
      photoPath: photoPath ?? this.photoPath,
      ghostImagePath: ghostImagePath ?? this.ghostImagePath,
      poseId: poseId,
      gridType: gridType,
      isGridVisible: isGridVisible,
      gridOpacity: gridOpacity,
      ghostOpacity: ghostOpacity,
      ghostTransform: ghostTransform,
      targetTiltDegrees: targetTiltDegrees ?? this.targetTiltDegrees,
      isFavorite: isFavorite ?? this.isFavorite,
      zoomLevel: zoomLevel ?? this.zoomLevel,
      exposureOffset: exposureOffset ?? this.exposureOffset,
      cameraAspect: cameraAspect ?? this.cameraAspect,
      flashMode: flashMode ?? this.flashMode,
      timerSeconds: timerSeconds ?? this.timerSeconds,
      lensDirection: lensDirection ?? this.lensDirection,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.toIso8601String(),
    'photoPath': photoPath,
    'ghostImagePath': ghostImagePath,
    'poseId': poseId,
    'gridType': gridType,
    'isGridVisible': isGridVisible,
    'gridOpacity': gridOpacity,
    'ghostOpacity': ghostOpacity,
    'ghostTransform': ghostTransform.toMap(),
    'targetTiltDegrees': targetTiltDegrees,
    'isFavorite': isFavorite,
    'zoomLevel': zoomLevel,
    'exposureOffset': exposureOffset,
    'cameraAspect': cameraAspect,
    'flashMode': flashMode,
    'timerSeconds': timerSeconds,
    'lensDirection': lensDirection,
  };

  factory SavedAngle.fromMap(Map<dynamic, dynamic> map) {
    return SavedAngle(
      id: map['id'] as String,
      name: map['name'] as String? ?? 'Góc chụp',
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      photoPath: map['photoPath'] as String? ?? '',
      ghostImagePath: map['ghostImagePath'] as String?,
      poseId: map['poseId'] as String?,
      gridType: map['gridType'] as String? ?? 'thirds',
      isGridVisible: map['isGridVisible'] as bool? ?? true,
      gridOpacity: (map['gridOpacity'] as num?)?.toDouble() ?? 0.72,
      ghostOpacity: (map['ghostOpacity'] as num?)?.toDouble() ?? 0.4,
      ghostTransform: GhostTransform.fromMap(
        map['ghostTransform'] as Map<dynamic, dynamic>?,
      ),
      targetTiltDegrees: (map['targetTiltDegrees'] as num?)?.toDouble(),
      isFavorite: map['isFavorite'] as bool? ?? false,
      zoomLevel: (map['zoomLevel'] as num?)?.toDouble() ?? 1,
      exposureOffset: (map['exposureOffset'] as num?)?.toDouble() ?? 0,
      cameraAspect: map['cameraAspect'] as String? ?? '4:3',
      flashMode: map['flashMode'] as String? ?? 'off',
      timerSeconds: map['timerSeconds'] as int? ?? 0,
      lensDirection: map['lensDirection'] as String? ?? 'back',
    );
  }
}
