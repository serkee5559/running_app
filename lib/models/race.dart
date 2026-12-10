class Race {
  final String id;
  final String title;
  final int month;
  final String dateText;
  final String distances;
  final String region;
  final double? rating;
  final int reviewCount;
  final String description;
  final String url;
  final bool isOverseas;

  const Race({
    required this.id,
    required this.title,
    required this.month,
    required this.dateText,
    required this.distances,
    required this.region,
    this.rating,
    this.reviewCount = 0,
    this.description = '',
    this.url = '',
    this.isOverseas = false,
  });

  factory Race.fromJson(Map<String, dynamic> json) {
    return Race(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      month: (json['month'] as num?)?.toInt() ?? 1,
      dateText: json['dateText'] as String? ?? '',
      distances: json['distances'] as String? ?? '',
      region: json['region'] as String? ?? '기타',
      rating: (json['rating'] as num?)?.toDouble(),
      reviewCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
      description: json['description'] as String? ?? '',
      url: json['url'] as String? ?? '',
      isOverseas: json['isOverseas'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'month': month,
        'dateText': dateText,
        'distances': distances,
        'region': region,
        'rating': rating,
        'reviewCount': reviewCount,
        'description': description,
        'url': url,
        'isOverseas': isOverseas,
      };

  Race copyWith({
    double? rating,
    int? reviewCount,
  }) {
    return Race(
      id: id,
      title: title,
      month: month,
      dateText: dateText,
      distances: distances,
      region: region,
      rating: rating ?? this.rating,
      reviewCount: reviewCount ?? this.reviewCount,
      description: description,
      url: url,
      isOverseas: isOverseas,
    );
  }
}
