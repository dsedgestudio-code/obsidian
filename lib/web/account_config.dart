// The Supabase project behind the website's accounts (website/SETUP-ACCOUNTS.md).
//
// Both values are public by design: they ship to every browser. What keeps
// one person's data from another is the database's row level security
// (website/supabase/schema.sql), not these. Never put the service_role key
// here.
//
// Empty = accounts not set up; the site works exactly as without them.
const String supabaseUrl = '';
const String supabaseAnonKey = '';

bool get accountsConfigured =>
    supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
