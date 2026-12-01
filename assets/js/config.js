/* Fill these in after creating your Supabase project.
   Settings -> Data API  (URL)  and  Settings -> API Keys  (anon / publishable key).

   The anon key is MEANT to be public. It identifies the project, it does not
   grant access — every table is locked by row-level security, and answers are
   never sent to the browser. Never put the service_role key in this file. */

export const SUPABASE_URL = 'https://xlgzvsjubvktwzqyxjpx.supabase.co';
export const SUPABASE_ANON_KEY = 'sb_publishable_qWjHjsP3OYGKttc4QYbqDg_bhgIDjrf';

/* Where Google sends people back to after sign-in.
   Works unchanged on localhost and on GitHub Pages. */
export const REDIRECT_URL = window.location.origin + window.location.pathname;

/* Push notifications. The public half of the VAPID key pair made by
   tools/vapid_keys.py — public by design, like the anon key. The private half
   lives only in the GitHub secret VAPID_PRIVATE_KEY. Changing this key orphans
   every existing subscription, so make it once. Leave it empty to hide the
   notification switch entirely. */
export const VAPID_PUBLIC_KEY = 'BEMffuryrz_na02Y-tcLEdGyYRivY9ebfBBWoDa6-8O4gdxkwTOQ2Mv9MlHpgaoNwBVW9AXmc5NpAXRaeap9utk';

export const isConfigured =Boolean(SUPABASE_URL && SUPABASE_ANON_KEY);
