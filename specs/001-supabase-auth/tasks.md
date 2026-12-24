# Authentication validation tasks

See the [implementation plan](plan.md) and [quickstart](quickstart.md).

- Verify valid and invalid configuration, including the selected persistence backend.
- Test sign-up, email confirmation, password sign-in, OTP, password recovery and sign-out.
- Verify session restoration, token refresh, concurrent sign-out and account switching.
- Check OAuth redirects, state validation, PKCE, user cancellation and timeout.
- Exercise the browser client and React hooks against the same session.
- Build the Rust crate and verify a clean install of both browser packages from a pinned submodule.
