/// Retry policy for every provider in the app's `ProviderContainer`.
///
/// Riverpod 3 retries a failed provider on its own (up to 10 times, waiting
/// up to 6.4 s between tries) and reports it as *loading* the whole time.
/// When the server can't be reached, a screen would then show a spinner for
/// a minute or more instead of its error message and Retry button.
///
/// Screens here already offer Retry, and sync has its own retry loop, so a
/// failed provider reports its error straight away.
Duration? noAutomaticProviderRetry(int retryCount, Object error) => null;
