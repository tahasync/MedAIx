# Authentication providers

MedAIx uses Neon Managed Better Auth for email and password sessions. Google Sign-In stays on Firebase Auth. The API accepts either provider's access token and stores separate Neon and Firebase subject IDs on one MedAIx user row when a provider email is verified and uniquely matches an existing profile.

Firebase email/password credentials and password hashes are not copied into Neon. A previous Firebase email/password user needs to create a Neon password account. Neon assigns a new provider user ID; MedAIx profile data reconnects by a verified, unique email when the provider supplies that verification claim.

`NEON_AUTH_BASE_URL` is public client configuration and is compiled into `app/lib/core/config/neon_auth_config.dart`. The API loads `NEON_AUTH_BASE_URL` and `NEON_AUTH_JWKS_URL` from its environment or the root `.env.local`. Set both as Render service environment variables before deploying the API. Do not commit `.env` files or database credentials.
