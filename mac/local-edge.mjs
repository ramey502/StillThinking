// Only the local unpacked build gets this public key. Edge signs its own store package.
import { cpSync, readFileSync, writeFileSync } from 'node:fs';
const target = 'dist/本机试用/Edge';
cpSync('extension', target, {recursive:true});
const path = target + '/manifest.json';
const manifest = JSON.parse(readFileSync(path));
manifest.key = 'MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAle5AApsX9zCa3giwwWbCEpLG3kb5LrHB0MpCcgo5YQl/hjvfwzGBX1o3X7RUnW8YN8BGs754JJADOcRRtDLa+w0ErfQRMisEKp6jRrFQ/g30Yl1X/Dh493Wm2nk6/2qKD3M9OlZnHkX/L6tx98FTdNkr6R/c31xt9fm5Dp6PLSb148n17RgeQLQE6svk2tFPYDqigDKdZMeFIcOgbDSRx7NkLUucHMb2Fg3pUYpoJhrYBxs4nkfe50gIfklwYY78LDdCHg7t7w9saKa5hGjmiIhNJtIbbQ+JklRIsRCciMbVIaHDycNilkcHgkel0JCXr6UmaagZPVg1wOAaA7UIhQIDAQAB';
writeFileSync(path, JSON.stringify(manifest, null, 2));
