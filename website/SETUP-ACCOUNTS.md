# Turning on accounts (Sign in with Google)

About 15 minutes, once. Two free services: **Supabase** (stores accounts and
each person's lists) and **Google Cloud** (the "Sign in with Google" part).
Until this is done the site works exactly as before.

Replace `YOUR-SITE.vercel.app` below with your real Vercel address.

## 1. Create the Supabase project

1. Go to **supabase.com**, sign in, **New project**. Name: `obsidian`. Pick a
   region close to your family. Set a database password and keep it safe
   (you will not need it day to day).
2. When it is ready, open **Project Settings → API** (or **Data API**) and copy:
   - **Project URL**, like `https://abcdefgh.supabase.co`
   - **anon public** key (the long `eyJ...` one, or `sb_publishable_...`)
   - Do **not** copy or share the `service_role` / secret key.

## 2. Create the tables

1. In Supabase, open **SQL Editor → New query**.
2. Paste everything from `website/supabase/schema.sql` and press **Run**.
   It should say "Success. No rows returned".

## 3. Create the Google sign-in

1. Go to **console.cloud.google.com**, create a project named `Obsidian`.
2. **APIs & Services → OAuth consent screen**: choose **External**.
   App name `Obsidian`, your email as support and developer contact. Scopes:
   leave the defaults (email, profile, openid). Save.
   - While the app is in **Testing**, only people you add under
     **Test users** can sign in. Add your family's Gmail addresses there,
     or press **Publish app** so anyone with the link can sign in
     (email/profile do not need Google's review).
3. **APIs & Services → Credentials → Create credentials → OAuth client ID**:
   - Application type: **Web application**
   - **Authorized redirect URIs**: add
     `https://abcdefgh.supabase.co/auth/v1/callback`
     (your Project URL from step 1, plus `/auth/v1/callback`)
   - Create, then copy the **Client ID** and **Client secret**.

## 4. Connect Google to Supabase

1. Supabase → **Authentication → Sign In / Providers → Google**: turn it on,
   paste the Client ID and Client secret, **Save**.
2. Supabase → **Authentication → URL Configuration**:
   - **Site URL**: `https://YOUR-SITE.vercel.app`
   - **Redirect URLs**: add `https://YOUR-SITE.vercel.app/**` and
     `http://localhost:8099/**` (the second is for testing on this PC).

## 5. Put the two values in the app

Open `lib/web/account_config.dart` and fill in:

```dart
const String supabaseUrl = 'https://abcdefgh.supabase.co';
const String supabaseAnonKey = 'eyJ...';
```

Both are meant to be public (they ship to every browser); the database's
row level security is what keeps each person's data private. Then rebuild
(`website\build.ps1`), commit and push, and redeploy on Vercel.
