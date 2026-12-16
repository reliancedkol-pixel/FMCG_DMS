import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import { createClient } from '@supabase/supabase-js';
import { Client as PgClient } from 'pg';
import mysql from 'mysql2/promise';
import { MongoClient } from 'mongodb';
import sql from 'mssql';
import oracledb from 'oracledb';
import { createClient as createRedisClient } from 'redis';
import { createCipheriv, createDecipheriv, randomBytes } from 'node:crypto';
import { spawn } from 'node:child_process';
import { createReadStream, createWriteStream } from 'node:fs';
import { Readable, Transform } from 'node:stream';
import { mkdtemp, readFile, rm, stat } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pipeline } from 'node:stream/promises';
import { createGzip } from 'node:zlib';

const requiredEnv = ['SUPABASE_URL', 'SUPABASE_SERVICE_ROLE_KEY', 'DB_VAULT_KEY'];
for (const key of requiredEnv) if (!process.env[key]) throw new Error(`Missing required environment variable: ${key}`);
if (!/^[a-fA-F0-9]{64}$/.test(process.env.DB_VAULT_KEY)) throw new Error('DB_VAULT_KEY must be exactly 64 hexadecimal characters.');

const app = express();
const port = Number(process.env.PORT || 8787);
const archiveBucket = process.env.ARCHIVE_BUCKET || 'platform-database-archives';
const maxBackupBytes = Number(process.env.MAX_BACKUP_BYTES || 512 * 1024 * 1024);
const encryptionKey = Buffer.from(process.env.DB_VAULT_KEY, 'hex');
const supabaseAdmin = createClient(process.env.SUPABASE_URL, process.env.SUPABASE_SERVICE_ROLE_KEY, {
  auth: { autoRefreshToken: false, persistSession: false },
});

const allowedOrigins = (process.env.CORS_ORIGIN || '').split(',').map(x => x.trim()).filter(Boolean);

const asyncRoute = handler => (req, res, next) => Promise.resolve(handler(req, res, next)).catch(next);

app.use(helmet());
app.use(cors({
  origin(origin, callback) {
    if (!origin || allowedOrigins.includes(origin)) return callback(null, true);
    return callback(new Error('Origin is not allowed by the database gateway CORS policy.'));
  },
  methods: ['GET', 'POST', 'DELETE', 'OPTIONS'],
  allowedHeaders: ['Authorization', 'Content-Type'],
  maxAge: 600,
}));
app.use(express.json({ limit: '1mb' }));

function encryptSecret(value) {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', encryptionKey, iv);
  const encrypted = Buffer.concat([cipher.update(JSON.stringify({ password: value }), 'utf8'), cipher.final()]);
  return JSON.stringify({ v: 1, iv: iv.toString('base64'), tag: cipher.getAuthTag().toString('base64'), data: encrypted.toString('base64') });
}

function decryptSecret(value) {
  const record = JSON.parse(value);
  if (record.v !== 1) throw new Error('Unsupported encrypted credential version.');
  const decipher = createDecipheriv('aes-256-gcm', encryptionKey, Buffer.from(record.iv, 'base64'));
  decipher.setAuthTag(Buffer.from(record.tag, 'base64'));
  const clear = Buffer.concat([decipher.update(Buffer.from(record.data, 'base64')), decipher.final()]).toString('utf8');
  return JSON.parse(clear).password;
}

function publicConnection(row) {
  const { secret_ciphertext, secret_key_version, ...safe } = row;
  return { ...safe, secret_configured: Boolean(secret_ciphertext) };
}

function safeError(error) {
  const message = error instanceof Error ? error.message : String(error || 'Unknown error');
  return message.replace(/(password|pwd|secret|token)=([^\s&]+)/gi, '$1=[redacted]').slice(0, 1200);
}

function validateConnection(value) {
  const providers = ['supabase', 'neon', 'postgresql', 'mysql', 'mariadb', 'mongodb', 'sqlserver', 'oracle', 'redis'];
  const roles = ['source', 'target', 'both'];
  const sslModes = ['require', 'verify-full', 'disable'];
  const input = {
    label: String(value?.label || '').trim(),
    provider: String(value?.provider || ''),
    host: String(value?.host || '').trim(),
    port: Number(value?.port),
    database_name: String(value?.database_name || '').trim(),
    schema_name: String(value?.schema_name || 'public').trim(),
    username: String(value?.username || '').trim(),
    password: String(value?.password || ''),
    ssl_mode: String(value?.ssl_mode || 'require'),
    connection_role: String(value?.connection_role || 'both'),
  };
  const noAuthAllowed = input.provider === 'redis';
  if (!input.label || !input.host || !input.database_name || (!noAuthAllowed && (!input.username || !input.password))) throw new Error('Name, host and database are required; credentials are required except for Redis.');
  if (!providers.includes(input.provider)) throw new Error('Unsupported database provider.');
  if (!roles.includes(input.connection_role)) throw new Error('Invalid connection purpose.');
  if (!sslModes.includes(input.ssl_mode)) throw new Error('Invalid SSL mode.');
  if (!Number.isInteger(input.port) || input.port < 1 || input.port > 65535) throw new Error('Port must be between 1 and 65535.');
  if (!/^[A-Za-z0-9_$-]{1,63}$/.test(input.schema_name)) throw new Error('Schema name contains unsupported characters.');
  if (input.host.length > 255 || /[\s/@]/.test(input.host)) throw new Error('Enter a valid database host name.');
  if (input.password.length > 2048) throw new Error('Password is too long.');
  return input;
}

function pgConfig(connection, password) {
  return {
    host: connection.host,
    port: Number(connection.port),
    database: connection.database_name,
    user: connection.username,
    password,
    connectionTimeoutMillis: 10000,
    query_timeout: 20000,
    ssl: connection.ssl_mode === 'disable' ? false : { rejectUnauthorized: connection.ssl_mode === 'verify-full' },
    application_name: 'fmcg-dms-database-gateway',
  };
}

function pgSslMode(connection) {
  if (connection.ssl_mode === 'disable') return 'disable';
  return connection.ssl_mode === 'verify-full' ? 'verify-full' : 'require';
}

function mysqlConfig(connection, password) {
  return {
    host: connection.host,
    port: Number(connection.port),
    database: connection.database_name,
    user: connection.username,
    password,
    connectTimeout: 10000,
    enableKeepAlive: true,
    ssl: connection.ssl_mode === 'disable' ? undefined : { rejectUnauthorized: connection.ssl_mode === 'verify-full' },
  };
}

const providerRegistry = {
  supabase: { family: 'postgres', backup: true, migration: true, label: 'Supabase' },
  neon: { family: 'postgres', backup: true, migration: true, label: 'Neon' },
  postgresql: { family: 'postgres', backup: true, migration: true, label: 'PostgreSQL' },
  mysql: { family: 'mysql', backup: true, migration: true, label: 'MySQL' },
  mariadb: { family: 'mysql', backup: false, migration: false, label: 'MariaDB (connection test only)' },
  mongodb: { family: 'mongodb', backup: false, migration: false, label: 'MongoDB (connection test only)' },
  sqlserver: { family: 'sqlserver', backup: false, migration: false, label: 'Microsoft SQL Server (connection test only)' },
  oracle: { family: 'oracle', backup: false, migration: false, label: 'Oracle Database (connection test only)' },
  redis: { family: 'redis', backup: false, migration: false, label: 'Redis (connection test only)' },
};

async function testDatabase(connection, password) {
  const provider = connection.provider;
  if (provider === 'mysql' || provider === 'mariadb') {
    const db = await mysql.createConnection(mysqlConfig(connection, password));
    try {
      const [rows] = await db.query('SELECT VERSION() AS version, DATABASE() AS database_name');
      return { message: `${providerRegistry[provider].label} connection successful.`, serverVersion: rows[0]?.version, database: rows[0]?.database_name };
    } finally { await db.end(); }
  }
  if (['supabase', 'neon', 'postgresql'].includes(provider)) {
    const db = new PgClient(pgConfig(connection, password));
    await db.connect();
    try {
      const result = await db.query('select version() as version, current_database() as database_name, current_schema() as schema_name');
      return { message: `${providerRegistry[provider].label} connection successful.`, serverVersion: result.rows[0]?.version, database: result.rows[0]?.database_name, schema: result.rows[0]?.schema_name };
    } finally { await db.end(); }
  }
  if (provider === 'mongodb') {
    const uri = connection.host.startsWith('mongodb://') || connection.host.startsWith('mongodb+srv://')
      ? connection.host : `mongodb://${encodeURIComponent(connection.username)}:${encodeURIComponent(password)}@${connection.host}:${connection.port}/${encodeURIComponent(connection.database_name)}?authSource=admin`;
    const client = new MongoClient(uri, { serverSelectionTimeoutMS: 10000, connectTimeoutMS: 10000, tls: connection.ssl_mode !== 'disable' });
    try { await client.connect(); const result = await client.db(connection.database_name).command({ ping: 1 }); return { message: 'MongoDB connection successful.', database: connection.database_name, ping: result.ok === 1 }; }
    finally { await client.close(); }
  }
  if (provider === 'sqlserver') {
    const pool = await sql.connect({ server: connection.host, port: Number(connection.port), database: connection.database_name, user: connection.username, password, connectionTimeout: 10000, requestTimeout: 20000, options: { encrypt: connection.ssl_mode !== 'disable', trustServerCertificate: connection.ssl_mode !== 'verify-full' } });
    try { const result = await pool.request().query('SELECT @@VERSION AS version, DB_NAME() AS database_name'); return { message: 'Microsoft SQL Server connection successful.', serverVersion: result.recordset[0]?.version, database: result.recordset[0]?.database_name }; }
    finally { await pool.close(); }
  }
  if (provider === 'oracle') {
    const connectionString = `${connection.host}:${connection.port}/${connection.database_name}`;
    const db = await oracledb.getConnection({ user: connection.username, password, connectString: connectionString, connectTimeout: 10 });
    try { const result = await db.execute('SELECT * FROM v$version WHERE banner LIKE \'Oracle%\' FETCH FIRST 1 ROWS ONLY'); return { message: 'Oracle Database connection successful.', serverVersion: result.rows?.[0]?.[0] || 'Connected', database: connection.database_name }; }
    finally { await db.close(); }
  }
  if (provider === 'redis') {
    const scheme = connection.ssl_mode === 'disable' ? 'redis' : 'rediss';
    const credentials = connection.username || password
      ? `${connection.username ? `${encodeURIComponent(connection.username)}:` : ''}${encodeURIComponent(password)}@`
      : '';
    const url = connection.host.startsWith('redis://') || connection.host.startsWith('rediss://')
      ? connection.host : `${scheme}://${credentials}${connection.host}:${connection.port}`;
    const client = createRedisClient({ url, socket: { connectTimeout: 10000, reconnectStrategy: false } });
    try { await client.connect(); const pong = await client.ping(); return { message: 'Redis connection successful.', serverVersion: 'PING/PONG', database: pong }; }
    finally { if (client.isOpen) await client.quit(); }
  }
  throw new Error('No connection adapter is registered for this provider.');
}

async function requireGlobalAdmin(req, res, next) {
  try {
    const authorization = req.headers.authorization || '';
    const token = authorization.startsWith('Bearer ') ? authorization.slice(7) : '';
    if (!token) return res.status(401).json({ error: 'Authentication required.' });
    const { data: authData, error: authError } = await supabaseAdmin.auth.getUser(token);
    if (authError || !authData.user) return res.status(401).json({ error: 'Session is invalid or expired.' });
    const { data: profile, error: profileError } = await supabaseAdmin
      .from('profiles').select('is_global_super_admin,is_active').eq('user_id', authData.user.id).single();
    if (profileError || !profile?.is_active) return res.status(403).json({ error: 'Active platform administrator profile required.' });
    if (!profile.is_global_super_admin) return res.status(403).json({ error: 'Only the Global Super Admin can manage database connections.' });
    req.actor = authData.user;
    return next();
  } catch (error) { return res.status(500).json({ error: safeError(error) }); }
}

async function audit(actorId, eventType, outcome, detail = {}, connectionId = null, jobId = null) {
  await supabaseAdmin.from('platform_database_audit_events').insert({
    actor_user_id: actorId, event_type: eventType, outcome, detail, connection_id: connectionId, job_id: jobId,
  });
}

async function getConnection(id) {
  const { data, error } = await supabaseAdmin.from('platform_database_connections').select('*').eq('id', id).eq('is_active', true).single();
  if (error || !data) throw new Error('Saved database connection was not found or is inactive.');
  return { ...data, password: decryptSecret(data.secret_ciphertext) };
}

async function updateConnectionTest(connectionId, status, message) {
  await supabaseAdmin.from('platform_database_connections').update({
    last_test_at: new Date().toISOString(), last_test_status: status, last_test_message: message.slice(0, 500), updated_at: new Date().toISOString(),
  }).eq('id', connectionId);
}

async function createJob(job) {
  const { data, error } = await supabaseAdmin.from('platform_database_jobs').insert(job).select('*').single();
  if (error) throw error;
  return data;
}

async function updateJob(jobId, patch) {
  const { error } = await supabaseAdmin.from('platform_database_jobs').update({ ...patch, updated_at: new Date().toISOString() }).eq('id', jobId);
  if (error) throw error;
}

function runCommand(command, args, env, timeoutMs = 6 * 60 * 60 * 1000) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { env: { ...process.env, ...env }, stdio: ['ignore', 'ignore', 'pipe'] });
    let stderr = '';
    let timedOut = false;
    const timer = setTimeout(() => { timedOut = true; child.kill('SIGTERM'); }, timeoutMs);
    child.stderr.on('data', chunk => { stderr = (stderr + chunk.toString()).slice(-8000); });
    child.on('error', error => { clearTimeout(timer); reject(new Error(`${command} could not be started: ${safeError(error)}`)); });
    child.on('close', code => {
      clearTimeout(timer);
      if (code === 0) return resolve({ stderr });
      reject(new Error(timedOut ? `${command} timed out.` : `${command} failed (exit ${code}): ${stderr.slice(-1800)}`));
    });
  });
}

async function runDump(connection, password, directory) {
  if (!providerRegistry[connection.provider]?.backup) throw new Error(`${providerRegistry[connection.provider]?.label || connection.provider} connections can be tested and stored, but native backup is not enabled yet.`);
  const fileBase = `database-${Date.now()}`;
  if (connection.provider === 'mysql') {
    const file = join(directory, `${fileBase}.sql.gz`);
    const args = [
      `--host=${connection.host}`, `--port=${connection.port}`, `--user=${connection.username}`,
      '--single-transaction', '--routines', '--triggers', '--events', '--hex-blob', '--default-character-set=utf8mb4',
    ];
    if (connection.ssl_mode !== 'disable') args.push('--ssl');
    if (connection.ssl_mode === 'verify-full') args.push('--ssl-verify-server-cert');
    args.push(connection.database_name);
    const child = spawn('mysqldump', args, { env: { ...process.env, MYSQL_PWD: password }, stdio: ['ignore', 'pipe', 'pipe'] });
    let stderr = '';
    child.stderr.on('data', chunk => { stderr = (stderr + chunk.toString()).slice(-8000); });
    const exitPromise = new Promise((resolve, reject) => { child.on('error', reject); child.on('close', resolve); });
    await pipeline(child.stdout, createGzip({ level: 6 }), createWriteStream(file));
    const code = await exitPromise;
    if (code !== 0) throw new Error(`mysqldump failed (exit ${code}): ${stderr.slice(-1800)}`);
    return { file, filename: `${fileBase}.sql.gz`, kind: 'mysql-logical-backup' };
  }
  const file = join(directory, `${fileBase}.dump`);
  const args = [
    '--format=custom', '--no-owner', '--no-acl', '--verbose',
    '--host', connection.host, '--port', String(connection.port), '--username', connection.username,
    '--dbname', connection.database_name, '--schema', connection.schema_name, '--file', file,
  ];
  await runCommand('pg_dump', args, { PGPASSWORD: password, PGSSLMODE: pgSslMode(connection) });
  return { file, filename: `${fileBase}.dump`, kind: 'postgres-schema-backup', schema: connection.schema_name };
}

function encryptArchive(buffer) {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', encryptionKey, iv);
  const body = Buffer.concat([cipher.update(buffer), cipher.final()]);
  return Buffer.concat([Buffer.from('FMCGDB01'), iv, cipher.getAuthTag(), body]);
}

function createArchiveDecryptStream() {
  let header = Buffer.alloc(0);
  let decipher = null;
  return new Transform({
    transform(chunk, _encoding, callback) {
      try {
        if (!decipher) {
          header = Buffer.concat([header, chunk]);
          if (header.length < 36) return callback();
          if (header.subarray(0, 8).toString('ascii') !== 'FMCGDB01') return callback(new Error('Backup archive header is invalid.'));
          decipher = createDecipheriv('aes-256-gcm', encryptionKey, header.subarray(8, 20));
          decipher.setAuthTag(header.subarray(20, 36));
          const payload = header.subarray(36);
          if (payload.length) this.push(decipher.update(payload));
          header = Buffer.alloc(0);
          return callback();
        }
        this.push(decipher.update(chunk));
        return callback();
      } catch (error) { return callback(error); }
    },
    flush(callback) {
      try {
        if (!decipher) return callback(new Error('Backup archive is incomplete.'));
        this.push(decipher.final());
        return callback();
      } catch (error) { return callback(error); }
    },
  });
}

const pendingJobs = [];
let queueRunning = false;
function enqueueJob(job) {
  pendingJobs.push(job);
  void drainJobQueue();
}
async function drainJobQueue() {
  if (queueRunning) return;
  queueRunning = true;
  try {
    while (pendingJobs.length) {
      const job = pendingJobs.shift();
      if (job.job_type === 'backup') await executeBackup(job);
      else if (job.job_type === 'migration') await executeMigration(job);
    }
  } finally {
    queueRunning = false;
    if (pendingJobs.length) void drainJobQueue();
  }
}

async function executeBackup(job) {
  const directory = await mkdtemp(join(tmpdir(), 'fmcg-db-backup-'));
  try {
    await updateJob(job.id, { status: 'running', progress_percent: 5, started_at: new Date().toISOString() });
    const source = await getConnection(job.source_connection_id);
    const dump = await runDump(source, source.password, directory);
    const fileStat = await stat(dump.file);
    if (fileStat.size > maxBackupBytes) throw new Error(`Backup exceeds the configured ${maxBackupBytes} byte limit.`);
    await updateJob(job.id, { progress_percent: 65 });
    const clear = await readFile(dump.file);
    const protectedArchive = encryptArchive(clear);
    const objectPath = `${new Date().toISOString().slice(0,10)}/${job.id}/${dump.filename}.enc`;
    const { error: uploadError } = await supabaseAdmin.storage.from(archiveBucket).upload(objectPath, protectedArchive, {
      contentType: 'application/octet-stream', upsert: false, cacheControl: '0',
    });
    if (uploadError) throw uploadError;
    await updateJob(job.id, {
      status: 'completed', progress_percent: 100, archive_path: objectPath,
      archive_size_bytes: protectedArchive.length, completed_at: new Date().toISOString(),
      result: { message: 'Encrypted application-schema backup saved to private archive storage.', archiveKind: dump.kind, schema: dump.schema || source.database_name, fileName: dump.filename, encryptedAtRest: true, includesStorageObjects: false, includesManagedAuth: false },
    });
    await audit(job.created_by, 'database.backup.completed', 'success', { provider: source.provider, archiveSizeBytes: protectedArchive.length }, source.id, job.id);
  } catch (error) {
    const message = safeError(error);
    await updateJob(job.id, { status: 'failed', error_message: message, completed_at: new Date().toISOString() });
    await audit(job.created_by, 'database.backup.failed', 'failure', { error: message }, job.source_connection_id, job.id);
  } finally { await rm(directory, { recursive: true, force: true }); }
}

function quoteIdentifier(value) {
  return `\"${String(value).replaceAll('\"', '\"\"')}\"`;
}

async function assertReferencedAuthUsersExist(source, target) {
  const sourceDb = new PgClient(pgConfig(source, source.password));
  const targetDb = new PgClient(pgConfig(target, target.password));
  await sourceDb.connect();
  await targetDb.connect();
  try {
    const references = await sourceDb.query(`
      select kcu.table_schema, kcu.table_name, kcu.column_name
      from information_schema.key_column_usage kcu
      join information_schema.constraint_column_usage ccu
        on ccu.constraint_catalog=kcu.constraint_catalog
       and ccu.constraint_schema=kcu.constraint_schema
       and ccu.constraint_name=kcu.constraint_name
      where kcu.table_schema=$1 and ccu.table_schema='auth' and ccu.table_name='users' and ccu.column_name='id'
      order by kcu.table_name, kcu.column_name
    `, [source.schema_name]);
    const missing = [];
    for (const reference of references.rows) {
      const table = `${quoteIdentifier(reference.table_schema)}.${quoteIdentifier(reference.table_name)}`;
      const column = quoteIdentifier(reference.column_name);
      const values = await sourceDb.query(`select distinct ${column}::text as id from ${table} where ${column} is not null`);
      const ids = values.rows.map(row => row.id).filter(Boolean);
      for (let offset = 0; offset < ids.length; offset += 2000) {
        const batch = ids.slice(offset, offset + 2000);
        const present = await targetDb.query('select id::text as id from auth.users where id::text = any($1::text[])', [batch]);
        const presentIds = new Set(present.rows.map(row => row.id));
        for (const id of batch) if (!presentIds.has(id)) missing.push(id);
        if (missing.length > 100) break;
      }
      if (missing.length > 100) break;
    }
    if (missing.length) throw new Error(`Target Auth database is missing ${missing.length > 100 ? 'more than 100' : missing.length} user IDs referenced by the application data. Migrate/clone Supabase Auth users first, then retry the schema/data migration. Auth users and credentials are not copied by this job.`);
  } finally {
    await Promise.allSettled([sourceDb.end(), targetDb.end()]);
  }
}

async function runPostgresMigration(source, target, directory) {
  if (source.schema_name !== target.schema_name) throw new Error('Source and destination schema names must match for a native PostgreSQL migration.');
  const sameDatabase = source.host === target.host && Number(source.port) === Number(target.port) && source.database_name === target.database_name;
  if (sameDatabase) throw new Error('Source and destination resolve to the same database. Choose a different target.');
  const targetCheck = new PgClient(pgConfig(target, target.password));
  await targetCheck.connect();
  try {
    const compatibility = await targetCheck.query(`
      select to_regclass('auth.users') is not null as has_auth_users,
             exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='auth' and p.proname='uid') as has_auth_uid,
             exists (select 1 from pg_roles where rolname='authenticated') as has_authenticated_role
    `);
    const row = compatibility.rows[0];
    if (!row.has_auth_users || !row.has_auth_uid || !row.has_authenticated_role) {
      throw new Error('Target does not contain the Supabase Auth compatibility objects required by this DMS schema (auth.users, auth.uid(), authenticated role). Use a Supabase target or complete the documented compatibility setup first.');
    }
  } finally { await targetCheck.end(); }
  await assertReferencedAuthUsersExist(source, target);
  const dumpFile = join(directory, `migration-${Date.now()}.dump`);
  const dumpArgs = ['--format=custom', '--no-owner', '--no-acl', '--verbose', '--host', source.host, '--port', String(source.port), '--username', source.username, '--dbname', source.database_name, '--schema', source.schema_name, '--file', dumpFile];
  await runCommand('pg_dump', dumpArgs, { PGPASSWORD: source.password, PGSSLMODE: pgSslMode(source) });
  const restoreArgs = ['--no-owner', '--no-acl', '--clean', '--if-exists', '--exit-on-error', '--verbose', '--host', target.host, '--port', String(target.port), '--username', target.username, '--dbname', target.database_name, '--schema', target.schema_name, dumpFile];
  await runCommand('pg_restore', restoreArgs, { PGPASSWORD: target.password, PGSSLMODE: pgSslMode(target) });
}

async function runMysqlMigration(source, target, directory) {
  const sameDatabase = source.host === target.host && Number(source.port) === Number(target.port) && source.database_name === target.database_name;
  if (sameDatabase) throw new Error('Source and destination resolve to the same database. Choose a different target.');
  const dump = await runDump(source, source.password, directory);
  // MySQL logical files are gzip-compressed; pipe the archive into the destination client.
  const { createGunzip } = await import('node:zlib');
  const args = [`--host=${target.host}`, `--port=${target.port}`, `--user=${target.username}`, target.database_name];
  if (target.ssl_mode !== 'disable') args.splice(3, 0, '--ssl');
  if (target.ssl_mode === 'verify-full') args.splice(4, 0, '--ssl-verify-server-cert');
  const child = spawn('mysql', args, { env: { ...process.env, MYSQL_PWD: target.password }, stdio: ['pipe', 'ignore', 'pipe'] });
  let stderr = '';
  child.stderr.on('data', chunk => { stderr = (stderr + chunk.toString()).slice(-8000); });
  const exitPromise = new Promise((resolve, reject) => { child.on('error', reject); child.on('close', resolve); });
  await pipeline(createReadStream(dump.file), createGunzip(), child.stdin);
  const code = await exitPromise;
  if (code !== 0) throw new Error(`MySQL restore failed (exit ${code}): ${stderr.slice(-1800)}`);
}

async function executeMigration(job) {
  const directory = await mkdtemp(join(tmpdir(), 'fmcg-db-migrate-'));
  try {
    await updateJob(job.id, { status: 'running', progress_percent: 5, started_at: new Date().toISOString() });
    const source = await getConnection(job.source_connection_id);
    const target = await getConnection(job.target_connection_id);
    const sourceAdapter = providerRegistry[source.provider];
    const targetAdapter = providerRegistry[target.provider];
    if (!sourceAdapter?.migration || !targetAdapter?.migration) throw new Error('Native migration is not enabled for one or both selected providers. Connections can still be tested and stored; use a supported native engine pair.');
    if (sourceAdapter.family !== targetAdapter.family) throw new Error('Cross-engine migration is not enabled. A verified schema, data-type, constraint, routine, trigger and permission conversion layer is required.');
    if (sourceAdapter.family === 'mysql') await runMysqlMigration(source, target, directory);
    else if (sourceAdapter.family === 'postgres') await runPostgresMigration(source, target, directory);
    else throw new Error('No native migration runner is registered for this database family.');
    await updateJob(job.id, {
      status: 'completed', progress_percent: 100, completed_at: new Date().toISOString(),
      result: { message: 'Native database migration completed. Validate application behavior and all managed platform services before changing live traffic.', sourceProvider: source.provider, targetProvider: target.provider, schema: source.schema_name, includesManagedAuthUsers: false, includesStorageObjects: false },
    });
    await audit(job.created_by, 'database.migration.completed', 'success', { sourceProvider: source.provider, targetProvider: target.provider }, target.id, job.id);
  } catch (error) {
    const message = safeError(error);
    await updateJob(job.id, { status: 'failed', error_message: message, completed_at: new Date().toISOString() });
    await audit(job.created_by, 'database.migration.failed', 'failure', { error: message }, job.target_connection_id, job.id);
  } finally { await rm(directory, { recursive: true, force: true }); }
}

app.get('/health', (_req, res) => res.json({ ok: true, service: 'fmcg-dms-database-gateway', version: '1.0.0' }));
app.use('/api', requireGlobalAdmin);

app.get('/api/db-manager/overview', asyncRoute(async (_req, res) => {
  const [connections, jobs] = await Promise.all([
    supabaseAdmin.from('platform_database_connections').select('*').eq('is_active', true).order('created_at', { ascending: false }),
    supabaseAdmin.from('platform_database_jobs').select('*').order('created_at', { ascending: false }).limit(100),
  ]);
  if (connections.error) throw connections.error;
  if (jobs.error) throw jobs.error;
  res.json({ connections: (connections.data || []).map(publicConnection), jobs: jobs.data || [] });
}));

app.post('/api/db-manager/connections/test', asyncRoute(async (req, res) => {
  const input = validateConnection(req.body);
  const result = await testDatabase(input, input.password);
  await audit(req.actor.id, 'database.connection.test', 'success', { provider: input.provider, host: input.host, database: input.database_name });
  res.json({ ok: true, message: result.message, serverVersion: result.serverVersion });
}));

app.post('/api/db-manager/connections', asyncRoute(async (req, res) => {
  const input = validateConnection(req.body);
  await testDatabase(input, input.password);
  const { password, ...metadata } = input;
  const { data, error } = await supabaseAdmin.from('platform_database_connections').insert({
    ...metadata, secret_ciphertext: encryptSecret(password), secret_key_version: 1,
    last_test_at: new Date().toISOString(), last_test_status: 'success', last_test_message: 'Connection successful.', created_by: req.actor.id,
  }).select('*').single();
  if (error) throw error;
  await audit(req.actor.id, 'database.connection.created', 'success', { provider: input.provider, host: input.host, database: input.database_name }, data.id);
  res.status(201).json({ ok: true, message: 'Connection tested and saved securely.', connection: publicConnection(data) });
}));

app.post('/api/db-manager/connections/:id/test-draft', asyncRoute(async (req, res) => {
  const existing = await getConnection(req.params.id);
  const input = validateConnection({ ...req.body, password: String(req.body?.password || existing.password) });
  const result = await testDatabase(input, input.password);
  await audit(req.actor.id, 'database.connection.test-draft', 'success', { provider: input.provider, host: input.host, database: input.database_name }, existing.id);
  res.json({ ok: true, message: result.message, serverVersion: result.serverVersion });
}));

app.post('/api/db-manager/connections/:id/test', asyncRoute(async (req, res) => {
  const connection = await getConnection(req.params.id);
  try {
    const result = await testDatabase(connection, connection.password);
    await updateConnectionTest(connection.id, 'success', result.message);
    await audit(req.actor.id, 'database.connection.test', 'success', { provider: connection.provider }, connection.id);
    res.json({ ok: true, message: result.message, serverVersion: result.serverVersion });
  } catch (error) {
    const message = safeError(error); await updateConnectionTest(connection.id, 'failed', message);
    await audit(req.actor.id, 'database.connection.test', 'failure', { error: message }, connection.id);
    throw error;
  }
}));

app.put('/api/db-manager/connections/:id', asyncRoute(async (req, res) => {
  const existing = await getConnection(req.params.id);
  const incoming = { ...req.body, password: String(req.body?.password || existing.password) };
  const input = validateConnection(incoming);
  await testDatabase(input, input.password);
  const { password, ...metadata } = input;
  const update = {
    ...metadata,
    last_test_at: new Date().toISOString(), last_test_status: 'success', last_test_message: 'Connection successful.',
    updated_at: new Date().toISOString(),
  };
  if (req.body?.password) update.secret_ciphertext = encryptSecret(password);
  const { data, error } = await supabaseAdmin.from('platform_database_connections').update(update).eq('id', existing.id).select('*').single();
  if (error) throw error;
  await audit(req.actor.id, 'database.connection.updated', 'success', { provider: input.provider, host: input.host, database: input.database_name }, existing.id);
  res.json({ ok: true, message: 'Database connection updated and verified.', connection: publicConnection(data) });
}));

app.delete('/api/db-manager/connections/:id', asyncRoute(async (req, res) => {
  const { error } = await supabaseAdmin.from('platform_database_connections').update({ is_active: false, updated_at: new Date().toISOString() }).eq('id', req.params.id);
  if (error) throw error;
  await audit(req.actor.id, 'database.connection.disabled', 'success', {}, req.params.id);
  res.json({ ok: true });
}));

app.post('/api/db-manager/jobs/backup', asyncRoute(async (req, res) => {
  const source = await getConnection(req.body.connectionId);
  if (!['source', 'both'].includes(source.connection_role)) throw new Error('This connection is not configured as a backup source.');
  const job = await createJob({ job_type: 'backup', status: 'queued', source_connection_id: source.id, created_by: req.actor.id, result: {} });
  enqueueJob(job);
  res.status(202).json({ ok: true, jobId: job.id, message: 'Backup job queued.' });
}));

app.post('/api/db-manager/jobs/migrate', asyncRoute(async (req, res) => {
  const { sourceConnectionId, targetConnectionId, confirmTargetDatabase } = req.body || {};
  if (!sourceConnectionId || !targetConnectionId || sourceConnectionId === targetConnectionId) throw new Error('Choose two different connections.');
  const [source, target] = await Promise.all([getConnection(sourceConnectionId), getConnection(targetConnectionId)]);
  if (confirmTargetDatabase !== target.database_name) throw new Error('Destination database name confirmation does not match.');
  if (!['source', 'both'].includes(source.connection_role)) throw new Error('The selected source is not configured for source operations.');
  if (!['target', 'both'].includes(target.connection_role)) throw new Error('The selected destination is not configured for target operations.');
  if ((source.provider === 'mysql') !== (target.provider === 'mysql')) throw new Error('Cross-engine PostgreSQL ↔ MySQL migration is not enabled.');
  const job = await createJob({ job_type: 'migration', status: 'queued', source_connection_id: source.id, target_connection_id: target.id, created_by: req.actor.id, result: {} });
  enqueueJob(job);
  res.status(202).json({ ok: true, jobId: job.id, message: 'Migration job queued.' });
}));

app.get('/api/db-manager/jobs/:id/download', asyncRoute(async (req, res) => {
  const { data, error } = await supabaseAdmin.from('platform_database_jobs').select('archive_path,status,job_type,result').eq('id', req.params.id).single();
  if (error || !data) return res.status(404).json({ error: 'Backup job not found.' });
  if (data.status !== 'completed' || data.job_type !== 'backup' || !data.archive_path) return res.status(409).json({ error: 'Backup is not available for download yet.' });
  const { data: signed, error: signedError } = await supabaseAdmin.storage.from(archiveBucket).createSignedUrl(data.archive_path, 120);
  if (signedError) throw signedError;
  const archiveResponse = await fetch(signed.signedUrl);
  if (!archiveResponse.ok || !archiveResponse.body) throw new Error('Unable to retrieve the private backup archive.');
  const downloadName = String(data.result?.fileName || 'database-backup.dump').replace(/[\r\n"\\]/g, '_');
  res.setHeader('Content-Type', 'application/octet-stream');
  res.setHeader('Content-Disposition', `attachment; filename="${downloadName}"`);
  res.setHeader('Cache-Control', 'no-store');
  try { await pipeline(Readable.fromWeb(archiveResponse.body), createArchiveDecryptStream(), res); }
  catch (streamError) { if (!res.headersSent) throw streamError; res.destroy(streamError); }
}));

app.use((error, _req, res, _next) => {
  const message = safeError(error);
  if (process.env.NODE_ENV !== 'production') console.error(message);
  res.status(400).json({ error: message });
});

async function recoverQueuedJobs() {
  try {
    await supabaseAdmin.from('platform_database_jobs').update({
      status: 'failed', error_message: 'Gateway restarted while this job was running. Inspect the destination before retrying.', completed_at: new Date().toISOString(), updated_at: new Date().toISOString(),
    }).eq('status', 'running');
    const { data, error } = await supabaseAdmin.from('platform_database_jobs').select('*').eq('status', 'queued').order('created_at', { ascending: true }).limit(1000);
    if (error) throw error;
    for (const job of data || []) {
      if (job.job_type === 'backup' || job.job_type === 'migration') pendingJobs.push(job);
    }
    if (pendingJobs.length) void drainJobQueue();
  } catch (error) { console.error(`Database job recovery failed: ${safeError(error)}`); }
}

app.listen(port, '0.0.0.0', () => {
  console.log(`FMCG DMS Database Gateway listening on ${port}`);
  setTimeout(() => void recoverQueuedJobs(), 1500).unref();
});
