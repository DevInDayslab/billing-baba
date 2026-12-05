/// Public keys that verify the server-signed offline licence (`licence_token`
/// on `/auth/me`), by key id (`kid`).
///
/// Generate a key pair with `bun run scripts/generate-licence-key.ts` in
/// `apps/api`; it prints the line to add here. To rotate: add the new key id
/// here and release the app first, then switch the API to the new private key.
/// Remove an old key only once no supported app version needs it.
///
/// Until a production key is added, no token can verify, so offline the app
/// is read-only until it can reach the server.
const Map<String, List<int>> kLicencePublicKeys = <String, List<int>>{
  'lk-20261205': <int>[
    82, 185, 190, 17, 184, 58, 35, 105, 42, 73, 175, 96, 86, 62, 160, 228, //
    17, 87, 106, 235, 111, 212, 242, 2, 110, 40, 171, 219, 46, 231, 67, 213,
  ],
};
