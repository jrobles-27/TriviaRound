/* Supabase client, auth and the RPC wrappers.

   Design rule this file exists to enforce: the browser never receives a
   question's correct answer. Questions come back through RPCs that omit it,
   and grading happens inside Postgres. Until SUPABASE_URL is filled in,
   everything falls back to the sample data at the bottom so the pages render. */

import { SUPABASE_URL, SUPABASE_ANON_KEY, REDIRECT_URL, isConfigured } from './config.js';

const SUPABASE_ESM = 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.47.10/+esm';

let clientPromise = null;

export function getClient() {
  if (!isConfigured) return Promise.resolve(null);
  if (!clientPromise) {
    clientPromise = import(SUPABASE_ESM).then(({ createClient }) =>
      createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
        auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true },
      })
    );
  }
  return clientPromise;
}

/* ---------- auth ---------- */

export async function signInWithGoogle() {
  const sb = await getClient();
  if (!sb) throw new Error('Supabase is not configured yet.');
  const { error } = await sb.auth.signInWithOAuth({
    provider: 'google',
    options: { redirectTo: REDIRECT_URL },
  });
  if (error) throw error;
}

export async function signOut() {
  const sb = await getClient();
  if (sb) await sb.auth.signOut();
}

export async function getSession() {
  const sb = await getClient();
  if (!sb) return null;
  const { data } = await sb.auth.getSession();
  return data.session ?? null;
}

export async function onAuthChange(fn) {
  const sb = await getClient();
  if (!sb) return () => {};
  const { data } = sb.auth.onAuthStateChange((_event, session) => fn(session));
  return () => data.subscription.unsubscribe();
}

export async function getProfile() {
  const sb = await getClient();
  if (!sb) return null;
  const session = await getSession();
  if (!session) return null;
  const { data, error } = await sb
    .from('profiles')
    .select('id, username, display_name, avatar_url, role, country, favorite_categories, sprint_best')
    .eq('id', session.user.id)
    .maybeSingle();
  if (error) throw error;
  return data;
}

/* ---------- reads ---------- */

export async function getCategories() {
  const sb = await getClient();
  if (!sb) return DEMO.categories;
  const { data, error } = await sb.rpc('category_counts');
  if (error) throw error;
  return data;
}

export async function getMyStats() {
  const sb = await getClient();
  if (!sb) return DEMO.stats;
  const { data, error } = await sb.rpc('my_stats');
  if (error) throw error;
  return data;
}

export async function getDailyLeaderboard(limit = 5) {
  const sb = await getClient();
  if (!sb) return DEMO.leaderboard;
  const { data, error } = await sb.rpc('daily_leaderboard', { p_limit: limit });
  if (error) throw error;
  return data;
}

/* ---------- play ---------- */

/** Starts (or resumes) today's daily round. Returns { attempt_id, questions, answered }. */
export async function startDaily() {
  const sb = await getClient();
  if (!sb) return DEMO.round;
  const { data, error } = await sb.rpc('start_daily');
  if (error) throw error;
  return data;
}

/**
 * Today's daily round for a visitor with no account. Nothing is written down:
 * no attempt, no answers, no place on any board. Asking for a Google sign-in
 * before the first question is the most expensive thing on the site, so the
 * daily round does not ask.
 */
export async function guestDaily() {
  const sb = await getClient();
  if (!sb) return { ...DEMO.round, guest: true };
  const { data, error } = await sb.rpc('guest_daily');
  if (error) throw error;
  return data;
}

/**
 * Grades one answer for a guest. The database will only grade a question that
 * is in today's daily set, so this is not a way to read the bank.
 */
export async function gradeDailyQuestion(questionId, chosenIndex, msTaken) {
  const sb = await getClient();
  if (!sb) return demoGrade(questionId, chosenIndex);
  const { data, error } = await sb.rpc('grade_daily_question', {
    p_question_id: questionId,
    p_choice: chosenIndex,
    p_ms: msTaken,
  });
  if (error) throw error;
  return data;
}

/** Starts a free-play run. Returns { attempt_id, questions }. */
export async function startFreePlay(categorySlug = null, limit = 10) {
  const sb = await getClient();
  if (!sb) return DEMO.round;
  const { data, error } = await sb.rpc('start_free_play', {
    p_category: categorySlug,
    p_limit: limit,
  });
  if (error) throw error;
  return data;
}

/** Grades one answer server-side. Returns { is_correct, correct_index, explanation, points }. */
export async function submitAnswer(attemptId, questionId, chosenIndex, msTaken) {
  const sb = await getClient();
  if (!sb) return demoGrade(questionId, chosenIndex);
  const { data, error } = await sb.rpc('submit_answer', {
    p_attempt_id: attemptId,
    p_question_id: questionId,
    p_choice: chosenIndex,
    p_ms: msTaken,
  });
  if (error) throw error;
  return data;
}

export async function finishAttempt(attemptId) {
  const sb = await getClient();
  if (!sb) return { score: 0 };
  const { data, error } = await sb.rpc('finish_attempt', { p_attempt_id: attemptId });
  if (error) throw error;
  return data;
}

export async function reportQuestion(questionId, reason, detail) {
  const sb = await getClient();
  if (!sb) return { ok: true };
  const { error } = await sb.from('reports').insert({
    question_id: questionId,
    reason,
    detail,
  });
  if (error) throw error;
  return { ok: true };
}

/* ---------- shared RPC helper ---------- */

async function rpc(name, args = {}) {
  const sb = await getClient();
  if (!sb) throw new Error('Supabase is not configured yet. Add your keys in assets/js/config.js.');
  const { data, error } = await sb.rpc(name, args);
  if (error) throw error;
  return data;
}

/* ---------- archive, categories, rankings ---------- */

export const archiveDates = (limit = 60) => rpc('archive_dates', { p_limit: limit });
export const archiveRound = (date) => rpc('archive_round', { p_date: date });
export const categoryPage = (slug, limit = 40) => rpc('category_page', { p_slug: slug, p_limit: limit });
export const allTimeLeaderboard = (limit = 25) => rpc('all_time_leaderboard', { p_limit: limit });
export const myRank = () => rpc('my_rank');

/* ---------- random and sprint ---------- */

export const startRandom = (categories = null) =>
  rpc('start_random', { p_categories: categories });
export const startSprint = (seconds = 60) => rpc('start_sprint', { p_seconds: seconds });
export const nextQuestion = (attemptId, categories = null) =>
  rpc('next_question', { p_attempt_id: attemptId, p_categories: categories });
export const finishSprint = (attemptId) => rpc('finish_sprint', { p_attempt_id: attemptId });
export const myUnseenCount = () => rpc('my_unseen_count');

/* ---------- challenge ---------- */

/** Usernames matching what has been typed into the invite box. */
export const searchPlayers = (q, limit = 8) =>
  rpc('search_players', { p_q: q, p_limit: limit });
/** Up to five opponents, by username. */
export const createChallenge = (usernames, categories = null, count = 10, seconds = 60) =>
  rpc('create_challenge', {
    p_usernames: usernames, p_categories: categories,
    p_count: count, p_seconds: seconds,
  });
export const myChallenges = (limit = 30) => rpc('my_challenges', { p_limit: limit });
/** Hands over the questions AND starts the clock. There is no peeking call. */
export const startChallenge = (id) => rpc('start_challenge', { p_challenge_id: id });
export const submitChallengeAnswer = (id, questionId, choice, ms) =>
  rpc('submit_challenge_answer', {
    p_challenge_id: id, p_question_id: questionId, p_choice: choice, p_ms: ms,
  });
export const finishChallenge = (id) => rpc('finish_challenge', { p_challenge_id: id });
export const challengeStandings = (id) => rpc('challenge_standings', { p_challenge_id: id });

/* ---------- profile and statistics ---------- */

export const updateMyProfile = (patch) => rpc('update_my_profile', { p: patch });
export const myProfileStats = () => rpc('my_profile_stats');
export const siteStats = () => rpc('site_stats');
/** Admin only; the server checks, not us. */
export const adminSearchUsers = (q = null, limit = 50) =>
  rpc('admin_search_users', { p_q: q, p_limit: limit });
export const adminUserStats = (userId) => rpc('admin_user_stats', { p_user_id: userId });

/* ---------- contribute ---------- */

export const addSuggestion = (kind, title, body) =>
  rpc('add_suggestion', { p_kind: kind, p_title: title, p_body: body });

export async function mySuggestions() {
  const sb = await getClient();
  if (!sb) return [];
  const { data, error } = await sb
    .from('suggestions')
    .select('id, kind, title, body, status, created_at')
    .order('created_at', { ascending: false })
    .limit(20);
  if (error) throw error;
  return data ?? [];
}

/* ---------- push notifications ---------- */

/** Stores this device's push subscription against the signed-in player. */
export const savePushSubscription = (sub) =>
  rpc('save_push_subscription', {
    p_endpoint: sub.endpoint,
    p_p256dh: sub.keys?.p256dh,
    p_auth: sub.keys?.auth,
    p_user_agent: navigator.userAgent.slice(0, 300),
  });
export const deletePushSubscription = (endpoint) =>
  rpc('delete_push_subscription', { p_endpoint: endpoint });

/* ---------- the five boards ---------- */

export const dailyAllTime = (limit = 25) => rpc('daily_all_time', { p_limit: limit });
export const randomLeaderboard = (limit = 25) => rpc('random_leaderboard', { p_limit: limit });
export const sprintLeaderboard = (limit = 25) => rpc('sprint_leaderboard', { p_limit: limit });
/** Wins, counting only matches of four players or more. */
export const matchesLeaderboard = (limit = 25) => rpc('matches_leaderboard', { p_limit: limit });

/* ---------- match rooms ---------- */

export const listRooms = () => rpc('list_rooms');
/** Resets rooms whose players have all left, or that finished long ago. */
export const sweepRooms = () => rpc('sweep_rooms');
/** Throws with code 28P01 when the room has a password and this one is wrong. */
export const joinRoom = (roomId, password = null) =>
  rpc('join_room', { p_room_id: roomId, p_password: password });
export const leaveRoom = (roomId) => rpc('leave_room', { p_room_id: roomId });
/**
 * A null password leaves the room's as it is, so the host can change the
 * categories without resending it; '' takes the lock off.
 */
export const configureRoom = (roomId, questions, seconds, categories = [], password = null) =>
  rpc('configure_room', {
    p_room_id: roomId, p_questions: questions, p_seconds: seconds,
    p_categories: categories, p_password: password,
  });
export const startRoom = (roomId) => rpc('start_room', { p_room_id: roomId });
export const roomState = (roomId) => rpc('room_state', { p_room_id: roomId });
/** Null until the question's deadline has passed; the gate is server side. */
export const roomReveal = (roomId) => rpc('room_reveal', { p_room_id: roomId });
export const advanceRoom = (roomId, fromIndex) =>
  rpc('advance_room', { p_room_id: roomId, p_from_index: fromIndex });
export const submitRoomAnswer = (roomId, questionId, choice, ms) =>
  rpc('submit_room_answer', {
    p_room_id: roomId, p_question_id: questionId, p_choice: choice, p_ms: ms,
  });

/** Live updates for one room. Returns an unsubscribe function. */
export async function subscribeRoom(roomId, onChange) {
  const sb = await getClient();
  if (!sb) return () => {};
  const channel = sb
    .channel(`room-${roomId}`)
    .on('postgres_changes',
      { event: '*', schema: 'public', table: 'rooms', filter: `id=eq.${roomId}` },
      onChange)
    .on('postgres_changes',
      { event: '*', schema: 'public', table: 'room_players', filter: `room_id=eq.${roomId}` },
      onChange)
    .subscribe();
  return () => sb.removeChannel(channel);
}

/** Live updates for the lobby list. */
export async function subscribeLobby(onChange) {
  const sb = await getClient();
  if (!sb) return () => {};
  const channel = sb
    .channel('lobby')
    .on('postgres_changes', { event: '*', schema: 'public', table: 'rooms' }, onChange)
    .on('postgres_changes', { event: '*', schema: 'public', table: 'room_players' }, onChange)
    .subscribe();
  return () => sb.removeChannel(channel);
}

/* ---------- admin ---------- */

export const adminStats = () => rpc('admin_stats');
export const adminReports = (status = 'open') => rpc('admin_reports', { p_status: status });
export const adminSetReportStatus = (id, status) =>
  rpc('admin_set_report_status', { p_id: id, p_status: status });
/**
 * One page of the admin question list: `{ total, rows }`. The total is of
 * everything matching the filters, not of the page, so the pager can say how
 * many pages there are without asking twice.
 */
export const adminQuestions = ({
  search = null, status = null, category = null,
  limit = 50, offset = 0, sort = 'id', desc = true,
} = {}) =>
  rpc('admin_questions', {
    p_search: search, p_status: status, p_category: category,
    p_limit: limit, p_offset: offset, p_sort: sort, p_desc: desc,
  });
export const adminSetQuestionStatus = (id, status) =>
  rpc('admin_set_question_status', { p_id: id, p_status: status });
export const adminSaveQuestion = (question) => rpc('admin_save_question', { p: question });
export const adminImportQuestions = (rows) => rpc('admin_import_questions', { p_rows: rows });
/**
 * Every category with its live and draft counts. category_counts() is the
 * public one and counts only live questions; this one shows the drafts,
 * which is what says whether a new category is ready to appear.
 */
export const adminCategories = () => rpc('admin_categories');
/** `id` null creates. A blank slug is worked out from the name. */
export const adminSaveCategory = ({ id = null, name, slug = null, sortOrder = null }) =>
  rpc('admin_save_category', {
    p_id: id, p_name: name, p_slug: slug, p_sort_order: sortOrder,
  });
/** Refuses while the category still holds questions, drafts included. */
export const adminDeleteCategory = (id) => rpc('admin_delete_category', { p_id: id });

/** What players sent from the Contribute page. `null` or 'all' for everything. */
export const adminSuggestions = (status = 'new', limit = 200) =>
  rpc('admin_suggestions', { p_status: status, p_limit: limit });
export const adminSetSuggestionStatus = (id, status) =>
  rpc('admin_set_suggestion_status', { p_id: id, p_status: status });

/* ---------- sample data, used only before Supabase is configured ---------- */

const DEMO = {
  categories: [
    { slug: 'history', name: 'History', question_count: 312 },
    { slug: 'science', name: 'Science', question_count: 286 },
    { slug: 'mathematics', name: 'Mathematics', question_count: 164 },
    { slug: 'geography', name: 'Geography', question_count: 241 },
    { slug: 'technology', name: 'Technology', question_count: 198 },
    { slug: 'literature', name: 'Literature', question_count: 177 },
    { slug: 'film-tv', name: 'Film & TV', question_count: 254 },
    { slug: 'music', name: 'Music', question_count: 229 },
    { slug: 'sport', name: 'Sport', question_count: 203 },
    { slug: 'health-body', name: 'Health & Body', question_count: 146 },
    { slug: 'food', name: 'Food', question_count: 132 },
    { slug: 'art-design', name: 'Art & Design', question_count: 119 },
    { slug: 'language', name: 'Language', question_count: 108 },
    { slug: 'business', name: 'Business', question_count: 94 },
    { slug: 'politics', name: 'Politics', question_count: 87 },
  ],
  stats: {
    streak: 0,
    best_streak: 0,
    accuracy: null,
    answered: 0,
    best_rank: null,
    recent_scores: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  },
  // Sample names, so the board on the landing page shows its shape before
  // Supabase is connected. The real board starts empty each morning.
  leaderboard: [
    { username: 'mikaela.p', score: 980 },
    { username: 'juan.dlc', score: 955 },
    { username: 'sage_owl', score: 940 },
  ],
  round: {
    attempt_id: null,
    answered: 0,
    questions: [
      {
        id: 1,
        prompt: 'Which Philippine city is known as the Summer Capital of the country?',
        options: ['Tagaytay', 'Baguio', 'Sagada', 'Banaue'],
        category: 'History',
        country: 'Philippines',
        tags: [],
        difficulty: 'easy',
      },
      {
        id: 2,
        prompt: 'What is the chemical symbol for potassium?',
        options: ['P', 'Pt', 'K', 'Po'],
        category: 'Science',
        tags: [],
        difficulty: 'easy',
      },
      {
        id: 3,
        prompt: 'How many sides does a dodecagon have?',
        options: ['10', '12', '14', '20'],
        category: 'Mathematics',
        tags: [],
        difficulty: 'medium',
      },
    ],
  },
};

const DEMO_ANSWERS = {
  1: { correct_index: 1, explanation: 'Baguio sits about 1,500 m up in the Cordilleras, which keeps it far cooler than the lowlands.' },
  2: { correct_index: 2, explanation: 'K comes from kalium, the Latin name for potash.' },
  3: { correct_index: 1, explanation: 'Dodeca- is twelve.' },
};

function demoGrade(questionId, chosenIndex) {
  const a = DEMO_ANSWERS[questionId] ?? { correct_index: 0, explanation: null };
  const is_correct = chosenIndex === a.correct_index;
  return {
    is_correct,
    correct_index: a.correct_index,
    explanation: a.explanation,
    points: is_correct ? 95 : 0,
    demo: true,
  };
}

export const IS_DEMO = !isConfigured;
