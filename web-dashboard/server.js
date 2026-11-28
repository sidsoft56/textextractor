const express = require('express');
const mysql = require('mysql2/promise');
const path = require('path');

const app = express();
const PORT = 3000;

// --- MySQL Configuration (Matches your PowerShell setup) ---
const pool = mysql.createPool({
  host: '127.0.0.1',
  port: 3306,
  user: 'root',          // <-- Change if different
  password: '',          // <-- Put your MySQL password here
  database: 'ocr_db',
  waitForConnections: true,
  connectionLimit: 10
});

// Serve index.html and style.css from /public
app.use(express.static(path.join(__dirname, 'public')));

// 1. REST API: Fetch records in descending order with limit filter
app.get('/api/numbers', async (req, res) => {
  try {
    let limit = parseInt(req.query.limit, 10);
    if (isNaN(limit) || limit < 1) limit = 500;
    if (limit > 10000) limit = 10000;

    const [rows] = await pool.query(
      'SELECT id, captured_at, extracted_value FROM extracted_numbers ORDER BY id DESC LIMIT ?',
      [limit]
    );

    res.json(rows);
  } catch (err) {
    console.error('Database fetch error:', err.message);
    res.status(500).json({ error: 'Database error' });
  }
});

// 2. Server-Sent Events (SSE): Push newly added DB rows immediately to open browsers
const clients = new Set();
let lastKnownId = 0;

app.get('/api/stream', (req, res) => {
  res.setHeader('Content-Type', 'text/event-stream');
  res.setHeader('Cache-Control', 'no-cache');
  res.setHeader('Connection', 'keep-alive');
  res.flushHeaders();

  clients.add(res);

  req.on('close', () => {
    clients.delete(res);
  });
});

// Initialize lastKnownId on startup, then watch for new inserts every 300ms
async function startDbWatcher() {
  try {
    const [rows] = await pool.query('SELECT MAX(id) AS maxId FROM extracted_numbers');
    lastKnownId = rows[0]?.maxId || 0;
  } catch (err) {
    console.error('Initial MAX(id) check failed:', err.message);
  }

  setInterval(async () => {
    if (clients.size === 0) return; // Skip polling if no browser tab is open

    try {
      const [newRows] = await pool.query(
        'SELECT id, captured_at, extracted_value FROM extracted_numbers WHERE id > ? ORDER BY id ASC',
        [lastKnownId]
      );

      if (newRows.length > 0) {
        lastKnownId = newRows[newRows.length - 1].id;
        const payload = `data: ${JSON.stringify(newRows)}\n\n`;

        for (const client of clients) {
          client.write(payload);
        }
      }
    } catch (err) {
      console.error('Watcher error:', err.message);
    }
  }, 300);
}

app.listen(PORT, () => {
  console.log(`Live Multiplier Dashboard running at http://localhost:${PORT}`);
  startDbWatcher();
});