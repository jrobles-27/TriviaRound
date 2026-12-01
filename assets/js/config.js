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

export const isConfigured = Boolean(SUPABASE_URL && SUPABASE_ANON_KEY);
