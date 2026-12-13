/// Version of the sync server, reported by `/api/v1/info`. Release builds
/// set it with `-DVERSION=<x.y.z>`.
const serverVersion = String.fromEnvironment('VERSION', defaultValue: 'dev');
