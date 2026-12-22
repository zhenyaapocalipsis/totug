// Embed only the public VPS certificate. Never accepts or copies a private key.
const fs = require('node:fs');
const path = require('node:path');
const { X509Certificate } = require('node:crypto');
const pem = fs.readFileSync(process.argv[2], 'utf8');
if (pem.includes('PRIVATE KEY')) throw new Error('Public certificate required.');
const certificate = new X509Certificate(pem);
const ip = process.argv[3] || '129.101.123.70';
if (!/^\d+\.\d+\.\d+\.\d+$/.test(ip) || !certificate.checkIP(ip) || !certificate.checkHost('accounts.tyrants.invalid')) throw new Error('Certificate identity does not match the game server.');
if (new Date(certificate.validTo).getTime() < Date.now() + 30 * 86400000) throw new Error('Certificate expires too soon.');
const file = path.resolve(__dirname, '../../engine/godot/net/account_config.gd');
const source = 'extends RefCounted\n\n## Public pinned account-server identity; the private key stays on the VPS.\nconst URL := ' + JSON.stringify('https://' + ip + ':4433') + '\nconst CERTIFICATE_PEM := ' + JSON.stringify(certificate.toString()) + '\nconst SERVER_NAME := "accounts.tyrants.invalid"\n';
fs.writeFileSync(file, source);
console.log('Account client configured for HTTPS by IP. Certificate SHA-256: ' + certificate.fingerprint256);
