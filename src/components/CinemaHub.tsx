import React, { useEffect, useMemo, useState } from 'react';
import {
  Clapperboard,
  Film,
  Heart,
  MessageCircle,
  Play,
  Plus,
  Search,
  Send,
  Share2,
  ShieldCheck,
  Lock,
  Radio,
  Sparkles,
  X,
  UploadCloud,
  Trash2,
} from 'lucide-react';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  increment,
  limit,
  onSnapshot,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';
import { User as FirebaseUser } from 'firebase/auth';
import { db, handleFirestoreError, OperationType } from '../firebase';

export interface CinemaMovie {
  movieId: string;
  title: string;
  category: string;
  year: string;
  duration: string;
  quality: string;
  isFeature: boolean;
  isLive: boolean;
  description: string;
  thumbnailUrl: string;
  videoUrl: string;
  likesCount: number;
  commentsCount: number;
  sharesCount: number;
}

export interface CinemaComment {
  commentId: string;
  movieId: string;
  authorId: string;
  authorName: string;
  text: string;
  createdAt?: { toDate?: () => Date } | null;
}

export const DEFAULT_CINEMA_MOVIES: CinemaMovie[] = [
  {
    movieId: 'the-general-1926',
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
    likesCount: 0,
    commentsCount: 0,
    sharesCount: 0,
  },
  {
    movieId: 'house-on-haunted-hill-1959',
    title: 'House on Haunted Hill (Film complet)',
    category: 'Thriller & Action',
    year: '1959',
    duration: '1h 15min',
    quality: 'Film complet',
    isFeature: true,
    isLive: false,
    description:
      "Un millionnaire excentrique promet 10 000 $ à cinq invités s'ils survivent une nuit entière dans un manoir piégé.",
    thumbnailUrl: '',
    videoUrl: 'https://archive.org/download/house_on_haunted_hill_ipod/house_on_haunted_hill.mp4',
    likesCount: 0,
    commentsCount: 0,
    sharesCount: 0,
  },
  {
    movieId: 'night-of-living-dead-1968',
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
    likesCount: 0,
    commentsCount: 0,
    sharesCount: 0,
  },
  {
    movieId: 'his-girl-friday-1940',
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
    likesCount: 0,
    commentsCount: 0,
    sharesCount: 0,
  },
  {
    movieId: 'tears-of-steel',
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
    likesCount: 0,
    commentsCount: 0,
    sharesCount: 0,
  },
  {
    movieId: 'sintel',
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
    likesCount: 0,
    commentsCount: 0,
    sharesCount: 0,
  },
];

const ADMIN_EMAILS = ['djiogofoyet@gmail.com', 'djiogojunior3@gmail.com'];

const sanitizeSlug = (input: string): string =>
  input
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 48);

interface CinemaHubProps {
  isOpen: boolean;
  onClose: () => void;
  isConnected: boolean;
  installationId: string;
  userName: string;
  authUser: FirebaseUser | null;
  onNotify: (msg: string) => void;
}

export const CinemaHub: React.FC<CinemaHubProps> = ({
  isOpen,
  onClose,
  isConnected,
  installationId,
  userName,
  authUser,
  onNotify,
}) => {
  const [movies, setMovies] = useState<CinemaMovie[]>(DEFAULT_CINEMA_MOVIES);
  const [hasFirestoreMovies, setHasFirestoreMovies] = useState(false);
  const [selectedCategory, setSelectedCategory] = useState('Tous');
  const [searchQuery, setSearchQuery] = useState('');
  const [activeMovieId, setActiveMovieId] = useState<string | null>(null);
  const [comments, setComments] = useState<CinemaComment[]>([]);
  const [commentText, setCommentText] = useState('');
  const [likedIds, setLikedIds] = useState<Record<string, boolean>>({});
  const [isBusyLike, setIsBusyLike] = useState<Record<string, boolean>>({});
  const [isPostingComment, setIsPostingComment] = useState(false);
  const [isAdmin, setIsAdmin] = useState(false);
  const [isSeeding, setIsSeeding] = useState(false);
  const [showAddForm, setShowAddForm] = useState(false);

  const [newTitle, setNewTitle] = useState('');
  const [newCategory, setNewCategory] = useState('Action & Aventure');
  const [newYear, setNewYear] = useState('2026');
  const [newDuration, setNewDuration] = useState('1h 40min');
  const [newQuality, setNewQuality] = useState('HD • Complet');
  const [newIsFeature, setNewIsFeature] = useState(true);
  const [newIsLive, setNewIsLive] = useState(false);
  const [newDescription, setNewDescription] = useState('');
  const [newThumbnailUrl, setNewThumbnailUrl] = useState('');
  const [newVideoUrl, setNewVideoUrl] = useState('');
  const [isSavingNew, setIsSavingNew] = useState(false);

  const actorId = useMemo(() => {
    if (authUser?.uid) return authUser.uid;
    if (/^(OR|XV)-[A-Z0-9]{4}-[A-Z0-9]{4}$/.test(installationId)) return installationId;
    return 'OR-WEB0-0001';
  }, [authUser, installationId]);

  const displayActorName = useMemo(() => {
    const raw = (userName || authUser?.displayName || 'Client XB').trim();
    return raw.length >= 2 ? raw.slice(0, 60) : 'Client XB';
  }, [userName, authUser]);

  // Verify admin role when auth user changes
  useEffect(() => {
    if (!isOpen || !authUser || !authUser.emailVerified) {
      setIsAdmin(false);
      return;
    }
    if (authUser.email && ADMIN_EMAILS.includes(authUser.email)) {
      setIsAdmin(true);
      return;
    }
    let cancelled = false;
    void (async () => {
      try {
        const snap = await getDoc(doc(db, 'admins', authUser.uid));
        if (!cancelled) setIsAdmin(snap.exists());
      } catch {
        if (!cancelled) setIsAdmin(false);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [isOpen, authUser]);

  // Real-time Firestore listener on /movies
  useEffect(() => {
    if (!isOpen) return;
    const q = query(collection(db, 'movies'), limit(50));
    const unsub = onSnapshot(
      q,
      (snapshot) => {
        if (snapshot.empty) {
          setHasFirestoreMovies(false);
          setMovies(DEFAULT_CINEMA_MOVIES);
          return;
        }
        const rows: CinemaMovie[] = [];
        snapshot.forEach((docSnap) => {
          const d = docSnap.data();
          rows.push({
            movieId: String(d.movieId || docSnap.id),
            title: String(d.title || 'Sans titre'),
            category: String(d.category || 'Action & Aventure'),
            year: String(d.year || ''),
            duration: String(d.duration || ''),
            quality: String(d.quality || 'HD'),
            isFeature: Boolean(d.isFeature),
            isLive: Boolean(d.isLive),
            description: String(d.description || ''),
            thumbnailUrl: String(d.thumbnailUrl || ''),
            videoUrl: String(d.videoUrl || ''),
            likesCount: Math.max(0, Number(d.likesCount || 0)),
            commentsCount: Math.max(0, Number(d.commentsCount || 0)),
            sharesCount: Math.max(0, Number(d.sharesCount || 0)),
          });
        });
        rows.sort((a, b) => Number(b.isFeature) - Number(a.isFeature) || b.likesCount - a.likesCount);
        setHasFirestoreMovies(true);
        setMovies(rows);
      },
      (err) => {
        console.warn('Cinema movies listener unavailable:', err?.message);
      }
    );
    return () => unsub();
  }, [isOpen]);

  const activeMovie = useMemo(
    () => movies.find((m) => m.movieId === activeMovieId) || null,
    [movies, activeMovieId]
  );

  // Real-time listener for whether current actor liked active movie + comments
  useEffect(() => {
    if (!isOpen || !activeMovieId || !hasFirestoreMovies) {
      setComments([]);
      return;
    }

    const likeRef = doc(db, 'movies', activeMovieId, 'likes', actorId);
    const unsubLike = onSnapshot(
      likeRef,
      (snap) => {
        setLikedIds((prev) => ({ ...prev, [activeMovieId]: snap.exists() }));
      },
      () => {
        // Ignore offline/transient errors
      }
    );

    const commentsQuery = query(
      collection(db, 'movies', activeMovieId, 'comments'),
      orderBy('createdAt', 'desc'),
      limit(50)
    );
    const unsubComments = onSnapshot(
      commentsQuery,
      (snap) => {
        const list: CinemaComment[] = [];
        snap.forEach((docSnap) => {
          const d = docSnap.data();
          list.push({
            commentId: String(d.commentId || docSnap.id),
            movieId: String(d.movieId || activeMovieId),
            authorId: String(d.authorId || ''),
            authorName: String(d.authorName || 'Anonyme'),
            text: String(d.text || ''),
            createdAt: d.createdAt || null,
          });
        });
        setComments(list);
      },
      (err) => {
        console.warn('Cinema comments listener error:', err?.message);
      }
    );

    return () => {
      unsubLike();
      unsubComments();
    };
  }, [isOpen, activeMovieId, actorId, hasFirestoreMovies]);

  const categories = useMemo(() => {
    const set = new Set<string>(['Tous', 'Grands films']);
    for (const m of movies) {
      if (m.isLive) set.add('En direct');
      if (m.category) set.add(m.category);
    }
    return Array.from(set);
  }, [movies]);

  const filteredMovies = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return movies.filter((m) => {
      const catOk =
        selectedCategory === 'Tous' ||
        (selectedCategory === 'Grands films'
          ? m.isFeature
          : selectedCategory === 'En direct'
          ? m.isLive
          : m.category === selectedCategory);
      const queryOk =
        !q ||
        m.title.toLowerCase().includes(q) ||
        m.description.toLowerCase().includes(q) ||
        m.category.toLowerCase().includes(q);
      return catOk && queryOk;
    });
  }, [movies, selectedCategory, searchQuery]);

  const handleSeedCatalog = async () => {
    if (!isAdmin) return;
    setIsSeeding(true);
    try {
      const batch = writeBatch(db);
      for (const m of DEFAULT_CINEMA_MOVIES) {
        batch.set(doc(db, 'movies', m.movieId), {
          ...m,
          likesCount: 0,
          commentsCount: 0,
          sharesCount: 0,
          createdAt: serverTimestamp(),
          updatedAt: serverTimestamp(),
        });
      }
      await batch.commit();
      onNotify('Catalogue des 6 films publié en temps réel sur Firestore.');
    } catch (error) {
      handleFirestoreError(error, OperationType.WRITE, 'movies');
    } finally {
      setIsSeeding(false);
    }
  };

  const handleToggleLike = async (movie: CinemaMovie) => {
    if (!hasFirestoreMovies) {
      onNotify("Connectez-vous en admin et publiez d'abord le catalogue sur Firestore.");
      return;
    }
    if (isBusyLike[movie.movieId]) return;
    setIsBusyLike((prev) => ({ ...prev, [movie.movieId]: true }));
    const movieRef = doc(db, 'movies', movie.movieId);
    const likeRef = doc(db, 'movies', movie.movieId, 'likes', actorId);
    try {
      const existingLike = await getDoc(likeRef);
      const batch = writeBatch(db);
      if (existingLike.exists()) {
        batch.delete(likeRef);
        batch.update(movieRef, {
          likesCount: increment(-1),
          updatedAt: serverTimestamp(),
        });
        await batch.commit();
        setLikedIds((prev) => ({ ...prev, [movie.movieId]: false }));
      } else {
        batch.set(likeRef, {
          likerId: actorId,
          movieId: movie.movieId,
          userName: displayActorName,
          createdAt: serverTimestamp(),
        });
        batch.update(movieRef, {
          likesCount: increment(1),
          updatedAt: serverTimestamp(),
        });
        await batch.commit();
        setLikedIds((prev) => ({ ...prev, [movie.movieId]: true }));
      }
    } catch (err) {
      console.error('Like error:', err);
      onNotify('Impossible de mettre à jour le like pour le moment.');
    } finally {
      setIsBusyLike((prev) => ({ ...prev, [movie.movieId]: false }));
    }
  };

  const handlePostComment = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!activeMovie) return;
    const text = commentText.trim().slice(0, 500);
    if (!text) return;
    if (!hasFirestoreMovies) {
      onNotify("Publiez d'abord le catalogue sur Firestore pour activer les commentaires.");
      return;
    }
    setIsPostingComment(true);
    try {
      const commentId = `c-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
      const batch = writeBatch(db);
      batch.set(doc(db, 'movies', activeMovie.movieId, 'comments', commentId), {
        commentId,
        movieId: activeMovie.movieId,
        authorId: actorId,
        authorName: displayActorName,
        text,
        createdAt: serverTimestamp(),
      });
      batch.update(doc(db, 'movies', activeMovie.movieId), {
        commentsCount: increment(1),
        updatedAt: serverTimestamp(),
      });
      await batch.commit();
      setCommentText('');
      onNotify('Commentaire publié en temps réel.');
    } catch (err) {
      console.error('Comment error:', err);
      onNotify("Impossible d'envoyer le commentaire.");
    } finally {
      setIsPostingComment(false);
    }
  };

  const handleDeleteComment = async (movieId: string, commentId: string) => {
    try {
      await deleteDoc(doc(db, 'movies', movieId, 'comments', commentId));
      onNotify('Commentaire supprimé.');
    } catch (err) {
      console.error('Delete comment error:', err);
    }
  };

  const handleShareMovie = async (movie: CinemaMovie) => {
    const shareText = `${movie.title} (${movie.duration}) — À regarder en temps réel sur XB TUNNEL Cinéma !\n${movie.videoUrl}`;
    try {
      if (navigator.share) {
        await navigator.share({ title: movie.title, text: shareText, url: movie.videoUrl });
      } else if (navigator.clipboard) {
        await navigator.clipboard.writeText(shareText);
        onNotify('Lien du film copié pour le partage.');
      }
    } catch {
      // User cancelled share sheet
    }

    if (hasFirestoreMovies) {
      try {
        await updateDoc(doc(db, 'movies', movie.movieId), {
          sharesCount: increment(1),
          updatedAt: serverTimestamp(),
        });
      } catch {
        // Non-fatal counter update
      }
    }
  };

  const handleAddMovie = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!isAdmin) return;
    const title = newTitle.trim().slice(0, 120);
    const videoUrl = newVideoUrl.trim().slice(0, 800);
    if (!title || !/^https?:\/\//i.test(videoUrl)) {
      onNotify('Titre et lien vidéo http(s) valides requis.');
      return;
    }
    const baseSlug = sanitizeSlug(title) || 'film';
    const movieId = `${baseSlug}-${Date.now().toString(36).slice(-4)}`;
    setIsSavingNew(true);
    try {
      await setDoc(doc(db, 'movies', movieId), {
        movieId,
        title,
        category: newCategory.trim().slice(0, 40) || 'Action & Aventure',
        year: newYear.trim().slice(0, 10),
        duration: newDuration.trim().slice(0, 32),
        quality: newQuality.trim().slice(0, 16) || 'HD',
        isFeature: newIsFeature,
        isLive: newIsLive,
        description: newDescription.trim().slice(0, 600),
        thumbnailUrl: newThumbnailUrl.trim().slice(0, 500),
        videoUrl,
        likesCount: 0,
        commentsCount: 0,
        sharesCount: 0,
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      });
      setNewTitle('');
      setNewDescription('');
      setNewThumbnailUrl('');
      setNewVideoUrl('');
      setShowAddForm(false);
      onNotify(`"${title}" ajouté en temps réel sur tous les APK.`);
    } catch (error) {
      handleFirestoreError(error, OperationType.CREATE, `movies/${movieId}`);
    } finally {
      setIsSavingNew(false);
    }
  };

  if (!isOpen) return null;

  return (
    <div className="fixed inset-0 z-50 flex flex-col bg-[#021A2B]/98 text-sky-50 backdrop-blur-md">
      {/* Header */}
      <div className="flex items-center justify-between border-b border-[#145B7A] bg-[#062940] px-4 py-3 sm:px-6">
        <div className="flex items-center gap-3">
          <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-sky-500/20 text-sky-300 ring-1 ring-sky-400/40">
            <Clapperboard className="h-5 w-5" />
          </div>
          <div>
            <h2 className="text-base font-extrabold tracking-tight text-white sm:text-lg">
              XB TUNNEL Cinéma — Temps réel
            </h2>
            <p className="text-xs text-sky-300/80">
              Grands films complets • Likes, commentaires & partage synchronisés en direct
            </p>
          </div>
        </div>
        <div className="flex items-center gap-2">
          {isAdmin && (
            <button
              onClick={() => setShowAddForm((prev) => !prev)}
              className="inline-flex items-center gap-1.5 rounded-xl bg-sky-500 px-3 py-2 text-xs font-bold text-white transition hover:bg-sky-400"
            >
              <Plus className="h-4 w-4" />
              <span className="hidden sm:inline">Ajouter un film</span>
            </button>
          )}
          <button
            onClick={onClose}
            className="rounded-xl border border-[#145B7A] bg-[#0B3954] p-2 text-sky-200 transition hover:bg-[#145B7A]"
            aria-label="Fermer"
          >
            <X className="h-5 w-5" />
          </button>
        </div>
      </div>

      {/* Main Content */}
      <div className="flex-1 overflow-y-auto px-4 py-4 sm:px-6">
        <div className="mx-auto max-w-5xl space-y-4">
          {/* VPN Live Status Banner */}
          <div
            className={`flex flex-wrap items-center justify-between gap-3 rounded-2xl border p-3.5 ${
              isConnected
                ? 'border-emerald-500/50 bg-emerald-950/35'
                : 'border-amber-500/50 bg-amber-950/35'
            }`}
          >
            <div className="flex items-center gap-3">
              {isConnected ? (
                <ShieldCheck className="h-6 w-6 text-emerald-400" />
              ) : (
                <Lock className="h-6 w-6 text-amber-400" />
              )}
              <div>
                <p
                  className={`text-sm font-extrabold ${
                    isConnected ? 'text-emerald-300' : 'text-amber-300'
                  }`}
                >
                  {isConnected
                    ? 'VPN actif • Streaming temps réel débloqué'
                    : 'Aperçu actif • Connectez le VPN dans l’APK pour le tunnel chiffré'}
                </p>
                <p className="text-xs text-sky-200/80">
                  {hasFirestoreMovies
                    ? `${movies.length} titre(s) synchronisé(s) en temps réel avec Firestore`
                    : 'Catalogue local de secours actif (en attente de publication Firestore)'}
                </p>
              </div>
            </div>

            {isAdmin && !hasFirestoreMovies && (
              <button
                onClick={handleSeedCatalog}
                disabled={isSeeding}
                className="inline-flex items-center gap-2 rounded-xl bg-emerald-500 px-3.5 py-2 text-xs font-extrabold text-white transition hover:bg-emerald-400 disabled:opacity-60"
              >
                <UploadCloud className="h-4 w-4" />
                {isSeeding ? 'Publication...' : 'Publier les 6 films sur Firestore'}
              </button>
            )}
          </div>

          {/* Admin Add Movie Form */}
          {isAdmin && showAddForm && (
            <form
              onSubmit={handleAddMovie}
              className="grid gap-3 rounded-2xl border border-sky-400/40 bg-[#062940] p-4 sm:grid-cols-2"
            >
              <div className="sm:col-span-2">
                <h3 className="text-sm font-extrabold text-white">
                  Publier un nouveau grand film ou direct (MP4 / HLS .m3u8)
                </h3>
              </div>
              <input
                value={newTitle}
                onChange={(e) => setNewTitle(e.target.value)}
                placeholder="Titre du film"
                required
                className="rounded-xl border border-[#145B7A] bg-[#0B3954] px-3 py-2 text-sm text-white placeholder-sky-300/60"
              />
              <input
                value={newCategory}
                onChange={(e) => setNewCategory(e.target.value)}
                placeholder="Catégorie (ex: Action & Aventure)"
                className="rounded-xl border border-[#145B7A] bg-[#0B3954] px-3 py-2 text-sm text-white placeholder-sky-300/60"
              />
              <input
                value={newVideoUrl}
                onChange={(e) => setNewVideoUrl(e.target.value)}
                placeholder="URL vidéo HTTPS (.mp4 ou .m3u8)"
                required
                className="rounded-xl border border-[#145B7A] bg-[#0B3954] px-3 py-2 text-sm text-white placeholder-sky-300/60 sm:col-span-2"
              />
              <input
                value={newThumbnailUrl}
                onChange={(e) => setNewThumbnailUrl(e.target.value)}
                placeholder="URL miniature (optionnel)"
                className="rounded-xl border border-[#145B7A] bg-[#0B3954] px-3 py-2 text-sm text-white placeholder-sky-300/60 sm:col-span-2"
              />
              <input
                value={newYear}
                onChange={(e) => setNewYear(e.target.value)}
                placeholder="Année"
                className="rounded-xl border border-[#145B7A] bg-[#0B3954] px-3 py-2 text-sm text-white placeholder-sky-300/60"
              />
              <div className="flex gap-2">
                <input
                  value={newDuration}
                  onChange={(e) => setNewDuration(e.target.value)}
                  placeholder="Durée (1h 40min)"
                  className="w-1/2 rounded-xl border border-[#145B7A] bg-[#0B3954] px-3 py-2 text-sm text-white placeholder-sky-300/60"
                />
                <input
                  value={newQuality}
                  onChange={(e) => setNewQuality(e.target.value)}
                  placeholder="Qualité (HD)"
                  className="w-1/2 rounded-xl border border-[#145B7A] bg-[#0B3954] px-3 py-2 text-sm text-white placeholder-sky-300/60"
                />
              </div>
              <textarea
                value={newDescription}
                onChange={(e) => setNewDescription(e.target.value)}
                placeholder="Synopsis court..."
                rows={2}
                className="rounded-xl border border-[#145B7A] bg-[#0B3954] px-3 py-2 text-sm text-white placeholder-sky-300/60 sm:col-span-2"
              />
              <div className="flex flex-wrap items-center gap-4 text-xs font-semibold text-sky-200 sm:col-span-2">
                <label className="flex items-center gap-2">
                  <input
                    type="checkbox"
                    checked={newIsFeature}
                    onChange={(e) => setNewIsFeature(e.target.checked)}
                  />
                  Grand film (long métrage)
                </label>
                <label className="flex items-center gap-2">
                  <input
                    type="checkbox"
                    checked={newIsLive}
                    onChange={(e) => setNewIsLive(e.target.checked)}
                  />
                  Flux en direct (LIVE)
                </label>
                <div className="ml-auto flex gap-2">
                  <button
                    type="button"
                    onClick={() => setShowAddForm(false)}
                    className="rounded-xl border border-[#145B7A] px-3 py-2 text-xs text-sky-200"
                  >
                    Annuler
                  </button>
                  <button
                    type="submit"
                    disabled={isSavingNew}
                    className="rounded-xl bg-sky-500 px-4 py-2 text-xs font-bold text-white hover:bg-sky-400 disabled:opacity-60"
                  >
                    {isSavingNew ? 'Publication...' : 'Publier'}
                  </button>
                </div>
              </div>
            </form>
          )}

          {/* Active Movie Player + Real-Time Likes / Comments / Share */}
          {activeMovie && (
            <div className="overflow-hidden rounded-2xl border border-sky-500/40 bg-[#062940]">
              <div className="flex items-center justify-between border-b border-[#145B7A] px-4 py-2.5">
                <div className="flex items-center gap-2 truncate">
                  {activeMovie.isLive && (
                    <span className="inline-flex items-center gap-1 rounded-md bg-red-500 px-2 py-0.5 text-[10px] font-extrabold text-white">
                      <Radio className="h-3 w-3" /> DIRECT
                    </span>
                  )}
                  <h3 className="truncate text-sm font-extrabold text-white sm:text-base">
                    {activeMovie.title}
                  </h3>
                </div>
                <button
                  onClick={() => setActiveMovieId(null)}
                  className="rounded-lg bg-[#0B3954] px-2.5 py-1 text-xs font-semibold text-sky-200 hover:bg-[#145B7A]"
                >
                  Fermer le lecteur
                </button>
              </div>
              <div className="bg-black">
                <video
                  key={activeMovie.videoUrl}
                  src={activeMovie.videoUrl}
                  controls
                  autoPlay
                  playsInline
                  className="aspect-video w-full"
                />
              </div>
              <div className="space-y-4 p-4">
                <div className="flex flex-wrap items-center justify-between gap-3">
                  <div>
                    <p className="text-xs font-bold text-sky-300">
                      {activeMovie.category}
                      {activeMovie.year ? ` • ${activeMovie.year}` : ''}
                      {activeMovie.duration ? ` • ${activeMovie.duration}` : ''}
                    </p>
                    <p className="mt-1 max-w-2xl text-sm text-sky-100/90">
                      {activeMovie.description}
                    </p>
                  </div>
                  <div className="flex items-center gap-2">
                    <button
                      onClick={() => handleToggleLike(activeMovie)}
                      disabled={isBusyLike[activeMovie.movieId]}
                      className={`inline-flex items-center gap-1.5 rounded-xl border px-3.5 py-2 text-xs font-extrabold transition ${
                        likedIds[activeMovie.movieId]
                          ? 'border-rose-400 bg-rose-500/20 text-rose-300'
                          : 'border-[#145B7A] bg-[#0B3954] text-sky-100 hover:border-rose-400/70'
                      }`}
                    >
                      <Heart
                        className={`h-4 w-4 ${
                          likedIds[activeMovie.movieId] ? 'fill-rose-400 text-rose-400' : ''
                        }`}
                      />
                      <span className="tabular-nums">{activeMovie.likesCount}</span>
                    </button>
                    <div className="inline-flex items-center gap-1.5 rounded-xl border border-[#145B7A] bg-[#0B3954] px-3.5 py-2 text-xs font-extrabold text-sky-100">
                      <MessageCircle className="h-4 w-4 text-sky-300" />
                      <span className="tabular-nums">{activeMovie.commentsCount}</span>
                    </div>
                    <button
                      onClick={() => handleShareMovie(activeMovie)}
                      className="inline-flex items-center gap-1.5 rounded-xl border border-[#145B7A] bg-[#0B3954] px-3.5 py-2 text-xs font-extrabold text-sky-100 transition hover:border-sky-400"
                    >
                      <Share2 className="h-4 w-4 text-sky-300" />
                      <span className="tabular-nums">{activeMovie.sharesCount}</span>
                    </button>
                  </div>
                </div>

                {/* Real-Time Comments */}
                <div className="rounded-xl border border-[#145B7A] bg-[#021A2B]/80 p-3.5">
                  <h4 className="mb-2.5 flex items-center gap-2 text-xs font-extrabold uppercase tracking-wider text-sky-300">
                    <Sparkles className="h-3.5 w-3.5" /> Commentaires en temps réel
                  </h4>
                  <form onSubmit={handlePostComment} className="mb-3 flex gap-2">
                    <input
                      value={commentText}
                      onChange={(e) => setCommentText(e.target.value)}
                      maxLength={500}
                      placeholder="Écrire un commentaire..."
                      className="flex-1 rounded-xl border border-[#145B7A] bg-[#0B3954] px-3 py-2 text-sm text-white placeholder-sky-300/60 focus:border-sky-400 focus:outline-none"
                    />
                    <button
                      type="submit"
                      disabled={isPostingComment || !commentText.trim()}
                      className="inline-flex items-center gap-1.5 rounded-xl bg-sky-500 px-3.5 py-2 text-xs font-bold text-white transition hover:bg-sky-400 disabled:opacity-50"
                    >
                      <Send className="h-4 w-4" />
                      Envoyer
                    </button>
                  </form>
                  {comments.length === 0 ? (
                    <p className="py-3 text-center text-xs text-sky-300/70">
                      Aucun commentaire pour le moment. Soyez le premier à réagir !
                    </p>
                  ) : (
                    <div className="max-h-56 space-y-2 overflow-y-auto pr-1">
                      {comments.map((c) => (
                        <div
                          key={c.commentId}
                          className="flex items-start justify-between gap-2 rounded-xl border border-[#145B7A]/70 bg-[#062940] px-3 py-2"
                        >
                          <div className="min-w-0">
                            <p className="text-xs font-extrabold text-sky-300">{c.authorName}</p>
                            <p className="mt-0.5 break-words text-xs text-sky-50">{c.text}</p>
                          </div>
                          {(isAdmin || (authUser?.uid && c.authorId === authUser.uid)) && (
                            <button
                              onClick={() => handleDeleteComment(activeMovie.movieId, c.commentId)}
                              className="text-sky-300/60 hover:text-rose-400"
                              title="Supprimer"
                            >
                              <Trash2 className="h-3.5 w-3.5" />
                            </button>
                          )}
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              </div>
            </div>
          )}

          {/* Search & Category Filters */}
          <div className="flex flex-col gap-3 sm:flex-row sm:items-center">
            <div className="relative flex-1">
              <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-sky-300/70" />
              <input
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder="Rechercher un grand film, action, thriller..."
                className="w-full rounded-xl border border-[#145B7A] bg-[#0B3954] py-2 pl-9 pr-3 text-sm text-white placeholder-sky-300/60 focus:border-sky-400 focus:outline-none"
              />
            </div>
            <div className="no-scrollbar flex gap-2 overflow-x-auto pb-1 sm:pb-0">
              {categories.map((cat) => (
                <button
                  key={cat}
                  onClick={() => setSelectedCategory(cat)}
                  className={`whitespace-nowrap rounded-full border px-3 py-1.5 text-xs font-bold transition ${
                    selectedCategory === cat
                      ? 'border-sky-300 bg-sky-500 text-white'
                      : 'border-[#145B7A] bg-[#062940] text-sky-200 hover:bg-[#0B3954]'
                  }`}
                >
                  {cat}
                </button>
              ))}
            </div>
          </div>

          {/* Movie Grid */}
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            {filteredMovies.map((movie) => (
              <div
                key={movie.movieId}
                className="flex flex-col overflow-hidden rounded-2xl border border-[#145B7A] bg-[#062940] transition hover:border-sky-400/70"
              >
                <button
                  onClick={() => setActiveMovieId(movie.movieId)}
                  className="group relative flex h-40 w-full items-center justify-center bg-gradient-to-br from-sky-900 via-[#021A2B] to-cyan-950 text-left"
                >
                  {movie.thumbnailUrl ? (
                    <img
                      src={movie.thumbnailUrl}
                      alt={movie.title}
                      className="h-full w-full object-cover opacity-85 transition group-hover:scale-105"
                    />
                  ) : (
                    <Film className="h-12 w-12 text-sky-400/45" />
                  )}
                  <div className="absolute inset-0 bg-gradient-to-t from-black/75 via-black/15 to-transparent" />
                  <span
                    className={`absolute left-3 top-3 rounded-md px-2 py-0.5 text-[10px] font-extrabold text-white ${
                      movie.isLive
                        ? 'bg-red-500'
                        : movie.isFeature
                        ? 'bg-emerald-600'
                        : 'bg-sky-500'
                    }`}
                  >
                    {movie.isLive
                      ? 'EN DIRECT'
                      : movie.isFeature
                      ? 'GRAND FILM'
                      : movie.quality}
                  </span>
                  {movie.duration && !movie.isLive && (
                    <span className="absolute right-3 top-3 rounded-md bg-black/70 px-2 py-0.5 text-[10px] font-bold text-white">
                      {movie.duration}
                    </span>
                  )}
                  <div className="absolute flex h-12 w-12 items-center justify-center rounded-full border-2 border-white/80 bg-sky-500/90 text-white shadow-lg transition group-hover:scale-110">
                    <Play className="ml-0.5 h-5 w-5 fill-white" />
                  </div>
                </button>
                <div className="flex flex-1 flex-col p-3.5">
                  <div className="flex items-start justify-between gap-2">
                    <h3 className="line-clamp-1 text-sm font-extrabold text-white">
                      {movie.title}
                    </h3>
                    {movie.year && (
                      <span className="shrink-0 text-[11px] font-bold text-sky-300">
                        {movie.year}
                      </span>
                    )}
                  </div>
                  <p className="mt-0.5 text-[11px] font-bold text-sky-400">{movie.category}</p>
                  <p className="mt-1.5 line-clamp-2 flex-1 text-xs text-sky-100/80">
                    {movie.description}
                  </p>
                  <div className="mt-3 flex items-center justify-between border-t border-[#145B7A] pt-2.5">
                    <button
                      onClick={() => handleToggleLike(movie)}
                      disabled={isBusyLike[movie.movieId]}
                      className={`inline-flex items-center gap-1 text-xs font-bold transition ${
                        likedIds[movie.movieId] ? 'text-rose-400' : 'text-sky-200 hover:text-rose-300'
                      }`}
                    >
                      <Heart
                        className={`h-4 w-4 ${likedIds[movie.movieId] ? 'fill-rose-400' : ''}`}
                      />
                      <span className="tabular-nums">{movie.likesCount}</span>
                    </button>
                    <button
                      onClick={() => setActiveMovieId(movie.movieId)}
                      className="inline-flex items-center gap-1 text-xs font-bold text-sky-200 hover:text-white"
                    >
                      <MessageCircle className="h-4 w-4 text-sky-300" />
                      <span className="tabular-nums">{movie.commentsCount}</span>
                    </button>
                    <button
                      onClick={() => handleShareMovie(movie)}
                      className="inline-flex items-center gap-1 text-xs font-bold text-sky-200 hover:text-white"
                    >
                      <Share2 className="h-4 w-4 text-sky-300" />
                      <span className="tabular-nums">{movie.sharesCount}</span>
                    </button>
                  </div>
                </div>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>
  );
};
