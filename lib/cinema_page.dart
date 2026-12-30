import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

/// URL de secours du catalogue Cinéma (JSON GitHub).
const String kCinemaCatalogUrl =
    'https://raw.githubusercontent.com/meta-jeady/Versan/main/public/movies.json';

/// Configuration Firestore alignée avec `lib/main.dart` & `firebase-applet-config.json`.
const String _kProjectId = 'intricate-mile-5v4kj';
const String _kDatabaseId = 'ai-studio-darktunnel-378fad6e-12df-460c-9c91-3aa4921b312b';
const String _kApiKey = 'AIzaSyCVE6ZByoNGhZKUwAVNQjawrANrYbrScbw';

String get _kDocsBaseUrl =>
    'https://firestore.googleapis.com/v1/projects/$_kProjectId/databases/$_kDatabaseId/documents';

String _docResourcePath(String relativePath) =>
    'projects/$_kProjectId/databases/$_kDatabaseId/documents/$relativePath';

class CinemaItem {
  final String id;
  final String title;
  final String category;
  final String year;
  final String duration;
  final String quality;
  final bool isFeature;
  final bool isLive;
  final String description;
  final String thumbnailUrl;
  final String videoUrl;
  final int likesCount;
  final int commentsCount;
  final int sharesCount;

  const CinemaItem({
    required this.id,
    required this.title,
    required this.category,
    required this.year,
    required this.duration,
    required this.quality,
    this.isFeature = false,
    required this.isLive,
    required this.description,
    required this.thumbnailUrl,
    required this.videoUrl,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.sharesCount = 0,
  });

  CinemaItem copyWith({
    int? likesCount,
    int? commentsCount,
    int? sharesCount,
  }) {
    return CinemaItem(
      id: id,
      title: title,
      category: category,
      year: year,
      duration: duration,
      quality: quality,
      isFeature: isFeature,
      isLive: isLive,
      description: description,
      thumbnailUrl: thumbnailUrl,
      videoUrl: videoUrl,
      likesCount: likesCount ?? this.likesCount,
      commentsCount: commentsCount ?? this.commentsCount,
      sharesCount: sharesCount ?? this.sharesCount,
    );
  }

  factory CinemaItem.fromJson(Map<String, dynamic> map) {
    return CinemaItem(
      id: (map['movieId'] ?? map['id'] ?? '').toString().trim(),
      title: (map['title'] ?? 'Sans titre').toString().trim(),
      category: (map['category'] ?? 'Action & Aventure').toString().trim(),
      year: (map['year'] ?? '').toString().trim(),
      duration: (map['duration'] ?? '').toString().trim(),
      quality: (map['quality'] ?? 'HD').toString().trim(),
      isFeature: map['isFeature'] == true,
      isLive: map['isLive'] == true,
      description: (map['description'] ?? '').toString().trim(),
      thumbnailUrl: (map['thumbnailUrl'] ?? '').toString().trim(),
      videoUrl: (map['videoUrl'] ?? '').toString().trim(),
      likesCount: int.tryParse('${map['likesCount'] ?? 0}') ?? 0,
      commentsCount: int.tryParse('${map['commentsCount'] ?? 0}') ?? 0,
      sharesCount: int.tryParse('${map['sharesCount'] ?? 0}') ?? 0,
    );
  }

  factory CinemaItem.fromFirestoreDoc(Map<String, dynamic> doc) {
    final fields = (doc['fields'] as Map<String, dynamic>?) ?? {};
    final name = (doc['name'] ?? '').toString();
    final fallbackId = name.isNotEmpty ? name.split('/').last : '';

    String readStr(String key, [String def = '']) =>
        (fields[key]?['stringValue'] ?? def).toString().trim();
    bool readBool(String key) => fields[key]?['booleanValue'] == true;
    int readInt(String key) {
      final f = fields[key];
      if (f is Map) {
        if (f['integerValue'] != null) return int.tryParse('${f['integerValue']}') ?? 0;
        if (f['doubleValue'] != null) return (f['doubleValue'] as num).round();
      }
      return 0;
    }

    final movieId = readStr('movieId', fallbackId);
    return CinemaItem(
      id: movieId,
      title: readStr('title', 'Sans titre'),
      category: readStr('category', 'Action & Aventure'),
      year: readStr('year'),
      duration: readStr('duration'),
      quality: readStr('quality', 'HD'),
      isFeature: readBool('isFeature'),
      isLive: readBool('isLive'),
      description: readStr('description'),
      thumbnailUrl: readStr('thumbnailUrl'),
      videoUrl: readStr('videoUrl'),
      likesCount: readInt('likesCount').clamp(0, 10000000),
      commentsCount: readInt('commentsCount').clamp(0, 10000000),
      sharesCount: readInt('sharesCount').clamp(0, 10000000),
    );
  }

  bool get isValid => videoUrl.startsWith('http://') || videoUrl.startsWith('https://');
}

class CinemaComment {
  final String commentId;
  final String movieId;
  final String authorId;
  final String authorName;
  final String text;
  final DateTime? createdAt;

  const CinemaComment({
    required this.commentId,
    required this.movieId,
    required this.authorId,
    required this.authorName,
    required this.text,
    this.createdAt,
  });

  factory CinemaComment.fromFirestoreDoc(Map<String, dynamic> doc) {
    final fields = (doc['fields'] as Map<String, dynamic>?) ?? {};
    final name = (doc['name'] ?? '').toString();
    final fallbackId = name.isNotEmpty ? name.split('/').last : '';
    String readStr(String key, [String def = '']) =>
        (fields[key]?['stringValue'] ?? def).toString().trim();
    final tsRaw = fields['createdAt']?['timestampValue']?.toString();
    return CinemaComment(
      commentId: readStr('commentId', fallbackId),
      movieId: readStr('movieId'),
      authorId: readStr('authorId'),
      authorName: readStr('authorName', 'Anonyme'),
      text: readStr('text'),
      createdAt: tsRaw != null ? DateTime.tryParse(tsRaw) : null,
    );
  }
}

/// Catalogue de secours : 6 grands films & HD vérifiés (HTTP 206 streaming direct).
const List<CinemaItem> _kDefaultCinemaItems = [
  CinemaItem(
    id: 'the-general-1926',
    title: 'The General (Film complet)',
    category: 'Action & Aventure',
    year: '1926',
    duration: '1h 18min',
    quality: 'Film complet',
    isFeature: true,
    isLive: false,
    description:
        "Grand classique d'action et de cascades de Buster Keaton : une poursuite épique à toute vapeur à bord d'une locomotive volée.",
    thumbnailUrl: '',
    videoUrl: 'https://archive.org/download/The_General_Buster_Keaton/The_General_512kb.mp4',
  ),
  CinemaItem(
    id: 'house-on-haunted-hill-1959',
    title: 'House on Haunted Hill (Film complet)',
    category: 'Thriller & Action',
    year: '1959',
    duration: '1h 15min',
    quality: 'Film complet',
    isFeature: true,
    isLive: false,
    description:
        "Un millionnaire excentrique promet 10 000 \$ à cinq invités s'ils survivent une nuit entière dans un manoir piégé.",
    thumbnailUrl: '',
    videoUrl: 'https://archive.org/download/house_on_haunted_hill_ipod/house_on_haunted_hill.mp4',
  ),
  CinemaItem(
    id: 'night-of-living-dead-1968',
    title: 'Night of the Living Dead (HD)',
    category: 'Thriller & Action',
    year: '1968',
    duration: '1h 36min',
    quality: 'HD • Complet',
    isFeature: true,
    isLive: false,
    description:
        'Grand film culte en version HD remasterisée : des survivants se barricadent dans une ferme isolée pour affronter la nuit.',
    thumbnailUrl: '',
    videoUrl:
        'https://archive.org/download/Night_Of_The_Living_Dead_raw_HD_WS/NightOfTheLivingDeadRemasteredHD.mp4',
  ),
  CinemaItem(
    id: 'his-girl-friday-1940',
    title: 'His Girl Friday (Film complet)',
    category: 'Classiques',
    year: '1940',
    duration: '1h 32min',
    quality: 'Film complet',
    isFeature: true,
    isLive: false,
    description:
        'Grand film rythmé avec Cary Grant et Rosalind Russell : un rédacteur en chef prêt à tout pour retenir sa meilleure reporter.',
    thumbnailUrl: '',
    videoUrl: 'https://archive.org/download/his_girl_friday/his_girl_friday.mp4',
  ),
  CinemaItem(
    id: 'tears-of-steel',
    title: 'Tears of Steel',
    category: 'Action & Sci-Fi',
    year: '2012',
    duration: '12 min',
    quality: '720p HD',
    isFeature: false,
    isLive: false,
    description:
        "Dans un Amsterdam futuriste assiégé par des robots, une équipe de résistants tente une mission risquée pour sauver l'humanité.",
    thumbnailUrl: '',
    videoUrl: 'https://archive.org/download/Tears-of-Steel/tears_of_steel_720p.mp4',
  ),
  CinemaItem(
    id: 'sintel',
    title: 'Sintel',
    category: 'Action & Aventure',
    year: '2010',
    duration: '15 min',
    quality: 'HD',
    isFeature: false,
    isLive: false,
    description:
        "Une jeune guerrière traverse déserts glacés et cités antiques pour retrouver le jeune dragon qu'elle a sauvé.",
    thumbnailUrl: '',
    videoUrl: 'https://archive.org/download/Sintel/sintel-2048-stereo_512kb.mp4',
  ),
];

/// Client Firestore REST léger pour la synchro temps réel (catalogue, likes, commentaires, partage).
class _CinemaFirestoreApi {
  static String _safeActorId(String raw) {
    final trimmed = raw.trim().toUpperCase();
    if (RegExp(r'^(OR|XV)-[A-Z0-9]{4}-[A-Z0-9]{4}$').hasMatch(trimmed)) {
      return trimmed;
    }
    return 'OR-APP0-0001';
  }

  static String _safeUserName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length >= 2) {
      return trimmed.length > 60 ? trimmed.substring(0, 60) : trimmed;
    }
    return 'Client XB';
  }

  static Future<List<CinemaItem>?> fetchMovies() async {
    try {
      final uri = Uri.parse('$_kDocsBaseUrl/movies?pageSize=50&key=$_kApiKey');
      final resp = await http.get(uri).timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final docs = (data['documents'] as List?) ?? [];
      if (docs.isEmpty) return null;
      final items = docs
          .whereType<Map<String, dynamic>>()
          .map(CinemaItem.fromFirestoreDoc)
          .where((item) => item.isValid && item.id.isNotEmpty)
          .toList()
        ..sort((a, b) {
          final f = (b.isFeature ? 1 : 0) - (a.isFeature ? 1 : 0);
          if (f != 0) return f;
          return b.likesCount.compareTo(a.likesCount);
        });
      return items.isEmpty ? null : items;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> hasLiked(String movieId, String installationId) async {
    final likerId = _safeActorId(installationId);
    try {
      final uri = Uri.parse('$_kDocsBaseUrl/movies/$movieId/likes/$likerId?key=$_kApiKey');
      final resp = await http.get(uri).timeout(const Duration(seconds: 6));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> toggleLike({
    required String movieId,
    required String installationId,
    required String userName,
    required bool currentlyLiked,
  }) async {
    final likerId = _safeActorId(installationId);
    final safeName = _safeUserName(userName);
    final likePath = _docResourcePath('movies/$movieId/likes/$likerId');
    final moviePath = _docResourcePath('movies/$movieId');

    final writes = currentlyLiked
        ? <Map<String, dynamic>>[
            {'delete': likePath},
            {
              'transform': {
                'document': moviePath,
                'fieldTransforms': [
                  {
                    'fieldPath': 'likesCount',
                    'increment': {'integerValue': '-1'},
                  },
                  {
                    'fieldPath': 'updatedAt',
                    'setToServerValue': 'REQUEST_TIME',
                  },
                ],
              },
            },
          ]
        : <Map<String, dynamic>>[
            {
              'update': {
                'name': likePath,
                'fields': {
                  'likerId': {'stringValue': likerId},
                  'movieId': {'stringValue': movieId},
                  'userName': {'stringValue': safeName},
                },
              },
              'updateTransforms': [
                {
                  'fieldPath': 'createdAt',
                  'setToServerValue': 'REQUEST_TIME',
                },
              ],
              'currentDocument': {'exists': false},
            },
            {
              'transform': {
                'document': moviePath,
                'fieldTransforms': [
                  {
                    'fieldPath': 'likesCount',
                    'increment': {'integerValue': '1'},
                  },
                  {
                    'fieldPath': 'updatedAt',
                    'setToServerValue': 'REQUEST_TIME',
                  },
                ],
              },
            },
          ];

    try {
      final uri = Uri.parse('$_kDocsBaseUrl:commit?key=$_kApiKey');
      final resp = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'writes': writes}),
          )
          .timeout(const Duration(seconds: 8));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<List<CinemaComment>> fetchComments(String movieId) async {
    try {
      final uri = Uri.parse(
        '$_kDocsBaseUrl/movies/$movieId/comments?pageSize=50&orderBy=createdAt%20desc&key=$_kApiKey',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return const [];
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final docs = (data['documents'] as List?) ?? [];
      return docs
          .whereType<Map<String, dynamic>>()
          .map(CinemaComment.fromFirestoreDoc)
          .where((c) => c.text.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<bool> postComment({
    required String movieId,
    required String installationId,
    required String userName,
    required String text,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return false;
    final clipped = cleanText.length > 500 ? cleanText.substring(0, 500) : cleanText;
    final authorId = _safeActorId(installationId);
    final safeName = _safeUserName(userName);
    final rnd = Random.secure().nextInt(999999);
    final commentId = 'c-${DateTime.now().millisecondsSinceEpoch}-$rnd';
    final commentPath = _docResourcePath('movies/$movieId/comments/$commentId');
    final moviePath = _docResourcePath('movies/$movieId');

    final body = {
      'writes': [
        {
          'update': {
            'name': commentPath,
            'fields': {
              'commentId': {'stringValue': commentId},
              'movieId': {'stringValue': movieId},
              'authorId': {'stringValue': authorId},
              'authorName': {'stringValue': safeName},
              'text': {'stringValue': clipped},
            },
          },
          'updateTransforms': [
            {
              'fieldPath': 'createdAt',
              'setToServerValue': 'REQUEST_TIME',
            },
          ],
          'currentDocument': {'exists': false},
        },
        {
          'transform': {
            'document': moviePath,
            'fieldTransforms': [
              {
                'fieldPath': 'commentsCount',
                'increment': {'integerValue': '1'},
              },
              {
                'fieldPath': 'updatedAt',
                'setToServerValue': 'REQUEST_TIME',
              },
            ],
          },
        },
      ],
    };

    try {
      final uri = Uri.parse('$_kDocsBaseUrl:commit?key=$_kApiKey');
      final resp = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 8));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> incrementShare(String movieId) async {
    final moviePath = _docResourcePath('movies/$movieId');
    final body = {
      'writes': [
        {
          'transform': {
            'document': moviePath,
            'fieldTransforms': [
              {
                'fieldPath': 'sharesCount',
                'increment': {'integerValue': '1'},
              },
              {
                'fieldPath': 'updatedAt',
                'setToServerValue': 'REQUEST_TIME',
              },
            ],
          },
        },
      ],
    };
    try {
      final uri = Uri.parse('$_kDocsBaseUrl:commit?key=$_kApiKey');
      final resp = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 8));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}

/// Page Cinéma & Streaming temps réel intégrée à XB TUNNEL.
///
/// - Grands films complets + HD en streaming temps réel via le VPN.
/// - Likes, commentaires et partages synchronisés en direct avec Firestore.
class CinemaPage extends StatefulWidget {
  final ValueListenable<bool> isVpnConnectedListenable;
  final String installationId;
  final String userName;
  final void Function(String message)? onLog;

  const CinemaPage({
    super.key,
    required this.isVpnConnectedListenable,
    this.installationId = '',
    this.userName = '',
    this.onLog,
  });

  @override
  State<CinemaPage> createState() => _CinemaPageState();
}

class _CinemaPageState extends State<CinemaPage> {
  static const Color _bgTop = Color(0xFF044460);
  static const Color _bgMid = Color(0xFF021A2B);
  static const Color _bgBot = Color(0xFF010D18);
  static const Color _cardBg = Color(0xFF062940);
  static const Color _surface = Color(0xFF0B3954);
  static const Color _border = Color(0xFF145B7A);
  static const Color _accent = Color(0xFF0EA5E9);
  static const Color _accentLight = Color(0xFF38BDF8);
  static const Color _green = Color(0xFF10B981);
  static const Color _rose = Color(0xFFFB7185);
  static const Color _text = Color(0xFFF0F9FF);
  static const Color _text2 = Color(0xFFBAE6FD);
  static const Color _text3 = Color(0xFF7DD3FC);

  final TextEditingController _searchCtrl = TextEditingController();
  List<CinemaItem> _items = List<CinemaItem>.from(_kDefaultCinemaItems);
  final Set<String> _likedIds = <String>{};
  final Set<String> _busyLikeIds = <String>{};
  String _selectedCategory = 'Tous';
  String _searchQuery = '';
  bool _isLoadingCatalog = false;
  bool _usingFirestore = false;
  Timer? _livePollTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshCatalog());
    _livePollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted) unawaited(_refreshCatalog(silent: true));
    });
  }

  @override
  void dispose() {
    _livePollTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshCatalog({bool silent = false}) async {
    if (_isLoadingCatalog) return;
    if (!silent) setState(() => _isLoadingCatalog = true);
    try {
      final remoteMovies = await _CinemaFirestoreApi.fetchMovies();
      if (remoteMovies != null && remoteMovies.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _items = remoteMovies;
          _usingFirestore = true;
        });
        return;
      }

      if (!silent) {
        final resp = await http
            .get(Uri.parse('$kCinemaCatalogUrl?t=${DateTime.now().millisecondsSinceEpoch}'))
            .timeout(const Duration(seconds: 6));
        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body);
          if (decoded is Map<String, dynamic> && decoded['items'] is List) {
            final parsed = (decoded['items'] as List)
                .whereType<Map<String, dynamic>>()
                .map(CinemaItem.fromJson)
                .where((item) => item.isValid && item.id.isNotEmpty)
                .toList();
            if (parsed.isNotEmpty && mounted) {
              setState(() {
                _items = parsed;
                _usingFirestore = false;
              });
            }
          }
        }
      }
    } catch (_) {
      // Garde silencieusement les données locales en cache.
    } finally {
      if (mounted && !silent) {
        setState(() => _isLoadingCatalog = false);
      }
    }
  }

  Future<void> _toggleLike(CinemaItem item) async {
    if (!_usingFirestore) {
      _showSnack("Likes en direct disponibles dès publication du catalogue sur Firestore.");
      return;
    }
    if (_busyLikeIds.contains(item.id)) return;
    setState(() => _busyLikeIds.add(item.id));
    final alreadyLiked = _likedIds.contains(item.id);
    final ok = await _CinemaFirestoreApi.toggleLike(
      movieId: item.id,
      installationId: widget.installationId,
      userName: widget.userName,
      currentlyLiked: alreadyLiked,
    );
    if (!mounted) return;
    setState(() {
      _busyLikeIds.remove(item.id);
      if (ok) {
        if (alreadyLiked) {
          _likedIds.remove(item.id);
        } else {
          _likedIds.add(item.id);
        }
        final delta = alreadyLiked ? -1 : 1;
        _items = _items
            .map((m) => m.id == item.id
                ? m.copyWith(likesCount: max(0, m.likesCount + delta))
                : m)
            .toList();
      }
    });
    if (!ok) {
      _showSnack('Impossible de mettre à jour le like pour le moment.');
    }
  }

  Future<void> _shareItem(CinemaItem item) async {
    final msg =
        '${item.title} (${item.duration}) — Regarde-le en temps réel sur XB TUNNEL Cinéma !\n${item.videoUrl}';
    try {
      await Share.share(msg, subject: item.title);
    } catch (_) {}
    if (_usingFirestore) {
      final ok = await _CinemaFirestoreApi.incrementShare(item.id);
      if (ok && mounted) {
        setState(() {
          _items = _items
              .map((m) => m.id == item.id
                  ? m.copyWith(sharesCount: m.sharesCount + 1)
                  : m)
              .toList();
        });
      }
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  List<String> get _categories {
    final cats = <String>{'Tous', 'Grands films'};
    for (final item in _items) {
      if (item.isLive) cats.add('En direct');
      if (item.category.isNotEmpty) cats.add(item.category);
    }
    return cats.toList();
  }

  List<CinemaItem> get _filteredItems {
    final q = _searchQuery.trim().toLowerCase();
    return _items.where((item) {
      final matchesCategory = _selectedCategory == 'Tous' ||
          (_selectedCategory == 'Grands films'
              ? item.isFeature
              : _selectedCategory == 'En direct'
                  ? item.isLive
                  : item.category == _selectedCategory);
      final matchesQuery = q.isEmpty ||
          item.title.toLowerCase().contains(q) ||
          item.description.toLowerCase().contains(q) ||
          item.category.toLowerCase().contains(q);
      return matchesCategory && matchesQuery;
    }).toList();
  }

  void _openItem(CinemaItem item, bool isVpnConnected) {
    if (!isVpnConnected) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: _cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: _border),
          ),
          title: const Row(
            children: [
              Icon(Icons.lock_rounded, color: _accentLight, size: 22),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'VPN requis',
                  style: TextStyle(color: _text, fontWeight: FontWeight.w800, fontSize: 17),
                ),
              ),
            ],
          ),
          content: Text(
            'Connectez le VPN XB TUNNEL pour lancer "${item.title}" en streaming temps réel.',
            style: const TextStyle(color: _text2, fontSize: 14, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fermer', style: TextStyle(color: _text3)),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.power_settings_new_rounded, size: 18),
              label: const Text('Connecter', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
      return;
    }

    widget.onLog?.call('Cinéma : lecture de "${item.title}"');
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _CinemaPlayerPage(
          item: item,
          isVpnConnectedListenable: widget.isVpnConnectedListenable,
          installationId: widget.installationId,
          userName: widget.userName,
          usingFirestore: _usingFirestore,
          onLog: widget.onLog,
        ),
      ),
    ).then((_) {
      if (mounted) unawaited(_refreshCatalog(silent: true));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_bgTop, _bgMid, _bgBot],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: _text,
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cinéma & Direct',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _text),
              ),
              Text(
                'Grands films • Likes & commentaires en temps réel',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: _text3),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Actualiser',
              onPressed: _isLoadingCatalog ? null : () => _refreshCatalog(),
              icon: _isLoadingCatalog
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: _accentLight),
                    )
                  : const Icon(Icons.refresh_rounded, color: _text2),
            ),
          ],
        ),
        body: ValueListenableBuilder<bool>(
          valueListenable: widget.isVpnConnectedListenable,
          builder: (context, isVpnConnected, _) {
            final filtered = _filteredItems;
            return RefreshIndicator(
              color: _accentLight,
              backgroundColor: _cardBg,
              onRefresh: _refreshCatalog,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  _buildVpnStatusBanner(isVpnConnected),
                  const SizedBox(height: 14),
                  _buildSearchBar(),
                  const SizedBox(height: 12),
                  _buildCategoryStrip(),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Icon(
                          _usingFirestore ? Icons.cloud_done_rounded : Icons.movie_creation_outlined,
                          size: 14,
                          color: _usingFirestore ? _green : _text3,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _usingFirestore
                              ? 'Synchronisé en direct (Firestore • ${_items.length} titres)'
                              : '${_items.length} films prêts (grands films inclus)',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: _text3,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (filtered.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: _cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _border),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.movie_filter_outlined, size: 40, color: _text3),
                          SizedBox(height: 10),
                          Text(
                            'Aucun film ne correspond à votre recherche.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: _text2, fontSize: 13.5),
                          ),
                        ],
                      ),
                    )
                  else
                    ...filtered.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _buildMovieCard(item, isVpnConnected),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildVpnStatusBanner(bool isVpnConnected) {
    final color = isVpnConnected ? _green : const Color(0xFFF59E0B);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withOpacity(0.55), width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withOpacity(0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isVpnConnected ? Icons.shield_rounded : Icons.lock_outline_rounded,
              color: color,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isVpnConnected
                      ? 'VPN actif • Streaming débloqué'
                      : 'VPN déconnecté • Aperçu',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: isVpnConnected ? const Color(0xFF6EE7B7) : const Color(0xFFFCD34D),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isVpnConnected
                      ? 'Likez, commentez et partagez chaque film en temps réel.'
                      : "Activez le VPN sur l'accueil pour regarder les grands films.",
                  style: const TextStyle(fontSize: 11.5, color: _text2, height: 1.3),
                ),
              ],
            ),
          ),
          if (!isVpnConnected) ...[
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: Size.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Activer', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return TextField(
      controller: _searchCtrl,
      style: const TextStyle(color: _text, fontSize: 14),
      onChanged: (value) => setState(() => _searchQuery = value),
      decoration: InputDecoration(
        hintText: 'Rechercher un grand film, action, thriller...',
        hintStyle: const TextStyle(color: _text3, fontSize: 13.5),
        prefixIcon: const Icon(Icons.search_rounded, color: _text3, size: 20),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _searchQuery = '');
                },
                icon: const Icon(Icons.close_rounded, color: _text3, size: 18),
              )
            : null,
        filled: true,
        fillColor: _surface.withOpacity(0.85),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _accentLight, width: 1.4),
        ),
      ),
    );
  }

  Widget _buildCategoryStrip() {
    final categories = _categories;
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = categories[index];
          final active = cat == _selectedCategory;
          return GestureDetector(
            onTap: () => setState(() => _selectedCategory = cat),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? _accent : _surface.withOpacity(0.8),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: active ? _accentLight : _border, width: 1),
              ),
              child: Text(
                cat,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  color: active ? Colors.white : _text2,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMovieCard(CinemaItem item, bool isVpnConnected) {
    final liked = _likedIds.contains(item.id);
    return Material(
      color: _cardBg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: () => _openItem(item, isVpnConnected),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _border, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 164,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (item.thumbnailUrl.isNotEmpty)
                      Image.network(
                        item.thumbnailUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _posterFallback(item),
                      )
                    else
                      _posterFallback(item),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withOpacity(0.15),
                            Colors.black.withOpacity(0.72),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: item.isLive
                              ? const Color(0xFFEF4444)
                              : item.isFeature
                                  ? _green
                                  : _accent.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          item.isLive
                              ? 'EN DIRECT'
                              : item.isFeature
                                  ? 'GRAND FILM'
                                  : item.quality,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                    if (item.duration.isNotEmpty && !item.isLive)
                      Positioned(
                        top: 10,
                        right: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.65),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            item.duration,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    Center(
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isVpnConnected
                              ? _accent.withOpacity(0.92)
                              : Colors.black.withOpacity(0.65),
                          border: Border.all(color: Colors.white.withOpacity(0.85), width: 1.8),
                        ),
                        child: Icon(
                          isVpnConnected ? Icons.play_arrow_rounded : Icons.lock_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: _text,
                            ),
                          ),
                        ),
                        if (item.year.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            item.year,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _text3,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.category,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _accentLight,
                      ),
                    ),
                    if (item.description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.2, color: _text2, height: 1.35),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.only(top: 9),
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: _border, width: 0.8)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          InkWell(
                            onTap: () => _toggleLike(item),
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              child: Row(
                                children: [
                                  Icon(
                                    liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                    size: 18,
                                    color: liked ? _rose : _text2,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    '${item.likesCount}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: liked ? _rose : _text2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => _openItem(item, isVpnConnected),
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              child: Row(
                                children: [
                                  const Icon(Icons.chat_bubble_outline_rounded, size: 17, color: _text3),
                                  const SizedBox(width: 5),
                                  Text(
                                    '${item.commentsCount}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: _text2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => _shareItem(item),
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              child: Row(
                                children: [
                                  const Icon(Icons.share_rounded, size: 17, color: _text3),
                                  const SizedBox(width: 5),
                                  Text(
                                    '${item.sharesCount}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: _text2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _posterFallback(CinemaItem item) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0C4A6E), Color(0xFF021A2B), Color(0xFF0369A1)],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.local_movies_rounded, color: _accentLight, size: 42),
              const SizedBox(height: 6),
              Text(
                item.title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _text2,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CinemaPlayerPage extends StatefulWidget {
  final CinemaItem item;
  final ValueListenable<bool> isVpnConnectedListenable;
  final String installationId;
  final String userName;
  final bool usingFirestore;
  final void Function(String message)? onLog;

  const _CinemaPlayerPage({
    required this.item,
    required this.isVpnConnectedListenable,
    required this.installationId,
    required this.userName,
    required this.usingFirestore,
    this.onLog,
  });

  @override
  State<_CinemaPlayerPage> createState() => _CinemaPlayerPageState();
}

class _CinemaPlayerPageState extends State<_CinemaPlayerPage> {
  VideoPlayerController? _controller;
  bool _isInitializing = true;
  bool _isMuted = false;
  bool _showControls = true;
  String? _errorMessage;
  Timer? _hideControlsTimer;
  Timer? _socialPollTimer;

  late CinemaItem _liveItem;
  bool _liked = false;
  bool _busyLike = false;
  bool _postingComment = false;
  List<CinemaComment> _comments = const [];
  final TextEditingController _commentCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _liveItem = widget.item;
    unawaited(_initPlayer());
    if (widget.usingFirestore) {
      unawaited(_refreshSocial());
      _socialPollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (mounted) unawaited(_refreshSocial());
      });
    }
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    _socialPollTimer?.cancel();
    _commentCtrl.dispose();
    _controller?.removeListener(_onControllerUpdate);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _refreshSocial() async {
    try {
      final movies = await _CinemaFirestoreApi.fetchMovies();
      final liked = await _CinemaFirestoreApi.hasLiked(_liveItem.id, widget.installationId);
      final comments = await _CinemaFirestoreApi.fetchComments(_liveItem.id);
      if (!mounted) return;
      CinemaItem updated = _liveItem;
      if (movies != null) {
        for (final m in movies) {
          if (m.id == _liveItem.id) {
            updated = m;
            break;
          }
        }
      }
      setState(() {
        _liveItem = updated;
        _liked = liked;
        _comments = comments;
      });
    } catch (_) {}
  }

  Future<void> _toggleLike() async {
    if (!widget.usingFirestore) {
      _showMsg('Activez Firestore pour synchroniser les likes en direct.');
      return;
    }
    if (_busyLike) return;
    setState(() => _busyLike = true);
    final ok = await _CinemaFirestoreApi.toggleLike(
      movieId: _liveItem.id,
      installationId: widget.installationId,
      userName: widget.userName,
      currentlyLiked: _liked,
    );
    if (!mounted) return;
    setState(() {
      _busyLike = false;
      if (ok) {
        _liked = !_liked;
        final delta = _liked ? 1 : -1;
        _liveItem = _liveItem.copyWith(
          likesCount: max(0, _liveItem.likesCount + delta),
        );
      }
    });
  }

  Future<void> _postComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty || _postingComment) return;
    if (!widget.usingFirestore) {
      _showMsg('Activez Firestore pour publier des commentaires en direct.');
      return;
    }
    setState(() => _postingComment = true);
    final ok = await _CinemaFirestoreApi.postComment(
      movieId: _liveItem.id,
      installationId: widget.installationId,
      userName: widget.userName,
      text: text,
    );
    if (!mounted) return;
    setState(() => _postingComment = false);
    if (ok) {
      _commentCtrl.clear();
      unawaited(_refreshSocial());
      _showMsg('Commentaire publié en temps réel.');
    } else {
      _showMsg("Impossible d'envoyer le commentaire.");
    }
  }

  Future<void> _shareMovie() async {
    final msg =
        '${_liveItem.title} (${_liveItem.duration}) — Regarde-le en temps réel sur XB TUNNEL Cinéma !\n${_liveItem.videoUrl}';
    try {
      await Share.share(msg, subject: _liveItem.title);
    } catch (_) {}
    if (widget.usingFirestore) {
      final ok = await _CinemaFirestoreApi.incrementShare(_liveItem.id);
      if (ok && mounted) {
        setState(() {
          _liveItem = _liveItem.copyWith(sharesCount: _liveItem.sharesCount + 1);
        });
      }
    }
  }

  void _showMsg(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  void _onControllerUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _initPlayer() async {
    setState(() {
      _isInitializing = true;
      _errorMessage = null;
    });
    final previous = _controller;
    _controller = null;
    if (previous != null) {
      previous.removeListener(_onControllerUpdate);
      await previous.dispose();
    }

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.item.videoUrl),
    );
    _controller = controller;
    controller.addListener(_onControllerUpdate);

    try {
      await controller.initialize();
      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      await controller.play();
      if (!mounted) return;
      setState(() => _isInitializing = false);
      _scheduleHideControls();
    } catch (e) {
      widget.onLog?.call('Cinéma erreur : $e');
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage =
            'Impossible de charger le flux vidéo. Vérifiez votre connexion VPN puis réessayez.';
      });
    }
  }

  void _scheduleHideControls() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      final ctrl = _controller;
      if (mounted && ctrl != null && ctrl.value.isPlaying) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHideControls();
  }

  Future<void> _togglePlayPause() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (ctrl.value.isPlaying) {
      await ctrl.pause();
      _hideControlsTimer?.cancel();
      setState(() => _showControls = true);
    } else {
      await ctrl.play();
      _scheduleHideControls();
    }
  }

  Future<void> _seekBy(Duration delta) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _liveItem.isLive) return;
    var target = ctrl.value.position + delta;
    if (target < Duration.zero) target = Duration.zero;
    if (target > ctrl.value.duration) target = ctrl.value.duration;
    await ctrl.seekTo(target);
    _scheduleHideControls();
  }

  Future<void> _toggleMute() async {
    final ctrl = _controller;
    _isMuted = !_isMuted;
    if (ctrl != null && ctrl.value.isInitialized) {
      await ctrl.setVolume(_isMuted ? 0.0 : 1.0);
    }
    if (mounted) setState(() {});
    _scheduleHideControls();
  }

  Future<void> _openFullscreen() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _FullscreenVideoPage(
          controller: ctrl,
          title: _liveItem.title,
          isLive: _liveItem.isLive,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  String _formatDuration(Duration d) {
    final hh = d.inHours;
    final mm = (d.inMinutes % 60).toString().padLeft(2, '0');
    final ss = (d.inSeconds % 60).toString().padLeft(2, '0');
    return hh > 0 ? '$hh:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final isReady = ctrl != null && ctrl.value.isInitialized;
    final isPlaying = isReady && ctrl.value.isPlaying;
    final isBuffering = isReady && ctrl.value.isBuffering;
    final position = isReady ? ctrl.value.position : Duration.zero;
    final duration = isReady ? ctrl.value.duration : Duration.zero;

    return Scaffold(
      backgroundColor: const Color(0xFF010D18),
      appBar: AppBar(
        backgroundColor: const Color(0xFF021A2B),
        foregroundColor: const Color(0xFFF0F9FF),
        elevation: 0,
        title: Text(
          _liveItem.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: widget.isVpnConnectedListenable,
            builder: (_, connected, __) {
              if (connected) return const SizedBox.shrink();
              return Container(
                width: double.infinity,
                color: const Color(0xFF78350F),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: const Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Color(0xFFFCD34D), size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'VPN déconnecté : la lecture utilise actuellement votre réseau direct.',
                        style: TextStyle(color: Color(0xFFFEF3C7), fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          AspectRatio(
            aspectRatio: isReady && ctrl.value.aspectRatio > 0
                ? ctrl.value.aspectRatio.clamp(1.2, 2.4).toDouble()
                : 16 / 9,
            child: Container(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (isReady)
                    GestureDetector(
                      onTap: _toggleControls,
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: ctrl.value.aspectRatio,
                          child: VideoPlayer(ctrl),
                        ),
                      ),
                    ),
                  if (_isInitializing || isBuffering)
                    const Center(
                      child: CircularProgressIndicator(color: Color(0xFF38BDF8), strokeWidth: 3),
                    ),
                  if (_errorMessage != null)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.error_outline_rounded, color: Color(0xFFF87171), size: 42),
                            const SizedBox(height: 10),
                            Text(
                              _errorMessage!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 13),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed: _initPlayer,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0EA5E9),
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Réessayer'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (isReady && _showControls && _errorMessage == null)
                    GestureDetector(
                      onTap: _toggleControls,
                      child: Container(
                        color: Colors.black.withOpacity(0.38),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (!_liveItem.isLive)
                                  IconButton(
                                    onPressed: () => _seekBy(const Duration(seconds: -10)),
                                    icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 32),
                                  ),
                                const SizedBox(width: 12),
                                IconButton(
                                  onPressed: _togglePlayPause,
                                  iconSize: 52,
                                  icon: Icon(
                                    isPlaying
                                        ? Icons.pause_circle_filled_rounded
                                        : Icons.play_circle_filled_rounded,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                if (!_liveItem.isLive)
                                  IconButton(
                                    onPressed: () => _seekBy(const Duration(seconds: 10)),
                                    icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 32),
                                  ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                              child: Row(
                                children: [
                                  if (_liveItem.isLive)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEF4444),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        'EN DIRECT',
                                        style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                                      ),
                                    )
                                  else ...[
                                    Text(
                                      _formatDuration(position),
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                                    ),
                                    Expanded(
                                      child: Slider(
                                        value: duration.inMilliseconds > 0
                                            ? position.inMilliseconds.clamp(0, duration.inMilliseconds).toDouble()
                                            : 0,
                                        max: duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1,
                                        activeColor: const Color(0xFF38BDF8),
                                        inactiveColor: Colors.white30,
                                        onChanged: (v) {
                                          ctrl.seekTo(Duration(milliseconds: v.round()));
                                          _scheduleHideControls();
                                        },
                                      ),
                                    ),
                                    Text(
                                      _formatDuration(duration),
                                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                                    ),
                                  ],
                                  if (_liveItem.isLive) const Spacer(),
                                  IconButton(
                                    onPressed: _toggleMute,
                                    icon: Icon(
                                      _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: _openFullscreen,
                                    icon: const Icon(Icons.fullscreen_rounded, color: Colors.white, size: 22),
                                  ),
                                ],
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
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: const Color(0xFF062940),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF145B7A)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _liveItem.title,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFFF0F9FF)),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${_liveItem.category}${_liveItem.year.isNotEmpty ? ' • ${_liveItem.year}' : ''}${_liveItem.duration.isNotEmpty ? ' • ${_liveItem.duration}' : ''}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF38BDF8)),
                      ),
                      if (_liveItem.description.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          _liveItem.description,
                          style: const TextStyle(fontSize: 13, color: Color(0xFFBAE6FD), height: 1.45),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _busyLike ? null : _toggleLike,
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(
                                  color: _liked ? const Color(0xFFFB7185) : const Color(0xFF145B7A),
                                ),
                                foregroundColor: _liked ? const Color(0xFFFB7185) : Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: Icon(
                                _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                size: 18,
                              ),
                              label: Text('${_liveItem.likesCount}'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _shareMovie,
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Color(0xFF145B7A)),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.share_rounded, size: 18),
                              label: Text('Partager (${_liveItem.sharesCount})'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: const Color(0xFF062940),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF145B7A)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Commentaires en temps réel (${_liveItem.commentsCount})',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF7DD3FC)),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _commentCtrl,
                              maxLength: 500,
                              style: const TextStyle(color: Colors.white, fontSize: 13.5),
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: 'Écrire un commentaire...',
                                hintStyle: const TextStyle(color: Color(0xFF7DD3FC), fontSize: 13),
                                filled: true,
                                fillColor: const Color(0xFF0B3954),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(color: Color(0xFF145B7A)),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: _postingComment ? null : _postComment,
                            style: IconButton.styleFrom(backgroundColor: const Color(0xFF0EA5E9)),
                            icon: _postingComment
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_comments.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Center(
                            child: Text(
                              'Aucun commentaire pour le moment.',
                              style: TextStyle(color: Color(0xFF7DD3FC), fontSize: 12.5),
                            ),
                          ),
                        )
                      else
                        ..._comments.map(
                          (c) => Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF021A2B),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFF145B7A), width: 0.8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.authorName,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF38BDF8),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  c.text,
                                  style: const TextStyle(fontSize: 13, color: Color(0xFFF0F9FF)),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FullscreenVideoPage extends StatefulWidget {
  final VideoPlayerController controller;
  final String title;
  final bool isLive;

  const _FullscreenVideoPage({
    required this.controller,
    required this.title,
    required this.isLive,
  });

  @override
  State<_FullscreenVideoPage> createState() => _FullscreenVideoPageState();
}

class _FullscreenVideoPageState extends State<_FullscreenVideoPage> {
  bool _showOverlay = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    widget.controller.addListener(_onUpdate);
    _scheduleHide();
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.controller.removeListener(_onUpdate);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  void _scheduleHide() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 4), () {
      if (mounted && widget.controller.value.isPlaying) {
        setState(() => _showOverlay = false);
      }
    });
  }

  String _fmt(Duration d) {
    final hh = d.inHours;
    final mm = (d.inMinutes % 60).toString().padLeft(2, '0');
    final ss = (d.inSeconds % 60).toString().padLeft(2, '0');
    return hh > 0 ? '$hh:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final pos = ctrl.value.position;
    final dur = ctrl.value.duration;
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: () {
          setState(() => _showOverlay = !_showOverlay);
          if (_showOverlay) _scheduleHide();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: ctrl.value.aspectRatio > 0 ? ctrl.value.aspectRatio : 16 / 9,
                child: VideoPlayer(ctrl),
              ),
            ),
            if (_showOverlay)
              Container(
                color: Colors.black.withOpacity(0.35),
                child: SafeArea(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                            ),
                            Expanded(
                              child: Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (!widget.isLive)
                            IconButton(
                              onPressed: () {
                                final t = pos - const Duration(seconds: 10);
                                ctrl.seekTo(t < Duration.zero ? Duration.zero : t);
                                _scheduleHide();
                              },
                              icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 36),
                            ),
                          const SizedBox(width: 20),
                          IconButton(
                            onPressed: () async {
                              if (ctrl.value.isPlaying) {
                                await ctrl.pause();
                                _timer?.cancel();
                                setState(() => _showOverlay = true);
                              } else {
                                await ctrl.play();
                                _scheduleHide();
                              }
                            },
                            iconSize: 64,
                            icon: Icon(
                              ctrl.value.isPlaying
                                  ? Icons.pause_circle_filled_rounded
                                  : Icons.play_circle_filled_rounded,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 20),
                          if (!widget.isLive)
                            IconButton(
                              onPressed: () {
                                final t = pos + const Duration(seconds: 10);
                                ctrl.seekTo(t > dur ? dur : t);
                                _scheduleHide();
                              },
                              icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 36),
                            ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: Row(
                          children: [
                            if (widget.isLive)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEF4444),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'EN DIRECT',
                                  style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                                ),
                              )
                            else ...[
                              Text(_fmt(pos), style: const TextStyle(color: Colors.white, fontSize: 12)),
                              Expanded(
                                child: Slider(
                                  value: dur.inMilliseconds > 0
                                      ? pos.inMilliseconds.clamp(0, dur.inMilliseconds).toDouble()
                                      : 0,
                                  max: dur.inMilliseconds > 0 ? dur.inMilliseconds.toDouble() : 1,
                                  activeColor: const Color(0xFF38BDF8),
                                  inactiveColor: Colors.white30,
                                  onChanged: (v) {
                                    ctrl.seekTo(Duration(milliseconds: v.round()));
                                    _scheduleHide();
                                  },
                                ),
                              ),
                              Text(_fmt(dur), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                            ],
                            if (widget.isLive) const Spacer(),
                            IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.fullscreen_exit_rounded, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
