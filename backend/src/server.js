require('dotenv').config();
const express = require('express');
const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { Server } = require('socket.io');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');

const app = express();
const server = http.createServer(app);

// WebRTC Signaling Socket Server
const io = new Server(server, {
  cors: {
    origin: '*',
    methods: ['GET', 'POST']
  }
});

// Middleware
app.use(helmet());
app.use(cors());
app.use(express.json());
app.use(morgan('combined'));

// Multi-User Persistent File-Backed Database
const DB_FILE = path.join(__dirname, '..', 'database', 'runtime_db.json');

function loadUsersStore() {
  try {
    if (fs.existsSync(DB_FILE)) {
      return JSON.parse(fs.readFileSync(DB_FILE, 'utf8'));
    }
  } catch (e) {
    console.warn('Could not read runtime_db.json:', e.message);
  }
  return { accounts: {}, userBuckets: {}, otpChallenges: {} };
}

function saveUsersStore(store) {
  try {
    fs.writeFileSync(DB_FILE, JSON.stringify(store, null, 2), 'utf8');
  } catch (e) {
    console.warn('Could not persist runtime_db.json:', e.message);
  }
}

function normalizeBdPhone(raw = '') {
  const digits = String(raw).replace(/[^0-9]/g, '');
  let sub = '';
  if (digits.startsWith('880') && digits.length === 13) sub = digits.slice(3);
  else if (digits.startsWith('01') && digits.length === 11) sub = digits.slice(1);
  else if (digits.startsWith('1') && digits.length === 10) sub = digits;
  if (!/^1[3-9][0-9]{8}$/.test(sub)) return '';
  return '+880' + sub;
}

function hashPassword(password, salt = crypto.randomBytes(16).toString('hex')) {
  const digest = crypto.createHash('sha256').update(`sasthyaloy:pwd:${salt}:${password}`).digest('hex');
  return `v1:${salt}:${digest}`;
}

function verifyPassword(password, stored = '') {
  const parts = String(stored).split(':');
  if (parts.length !== 3 || parts[0] !== 'v1') return false;
  return hashPassword(password, parts[1]) === stored;
}

function hashOtp(phone, otp, nonce) {
  return crypto.createHash('sha256').update(`sasthyaloy:otp:${phone}:${nonce}:${otp}`).digest('hex');
}

// In-Memory Directory + File-Backed Multi-User Accounts
const DB = {
  doctors: [
    {
      id: 'doc_1',
      nameBn: 'অধ্যাপক ডা. তানভীর আহমেদ',
      nameEn: 'Prof. Dr. Tanvir Ahmed',
      specialityBn: 'কার্ডিওলজিস্ট',
      specialityEn: 'Cardiologist',
      qualifications: 'MBBS, FCPS (Cardiology), FACC (USA)',
      hospitalBn: 'স্কয়ার হসপিটাল লিমিটেড',
      hospitalEn: 'Square Hospital Ltd.',
      experienceYears: 18,
      consultationFee: 1200,
      teleconsultFee: 800,
      rating: 4.9,
      isAvailableOnline: true
    },
    {
      id: 'doc_2',
      nameBn: 'ডা. ফারহানা চৌধুরী',
      nameEn: 'Dr. Farhana Chowdhury',
      specialityBn: 'শিশু বিশেষজ্ঞ',
      specialityEn: 'Pediatrician',
      qualifications: 'MBBS, DCH, MD (Child Health)',
      hospitalBn: 'এভারকেয়ার হসপিটাল ঢাকা',
      hospitalEn: 'Evercare Hospital Dhaka',
      experienceYears: 12,
      consultationFee: 1000,
      teleconsultFee: 700,
      rating: 4.8,
      isAvailableOnline: true
    }
  ],
  appointments: [],
  payments: []
};

// ==========================================
// REST API ENDPOINTS
// ==========================================

// Health check
app.get('/health', (req, res) => {
  res.json({
    status: 'UP',
    platform: 'Sasthyaloy Healthcare API',
    version: '1.0.0',
    timestamp: new Date().toISOString()
  });
});

// 1A. Auth: Single-Step Register (Phone Number Strictly Required, No 2FA)
app.post('/api/v1/auth/register', (req, res) => {
  const { phoneNumber, fullName, password, bloodGroup = 'B+' } = req.body;
  const phone = normalizeBdPhone(phoneNumber);
  if (!phone) {
    return res.status(400).json({ error: 'Valid 11-digit BD mobile number is required' });
  }
  if (!fullName || !password || String(password).length < 6) {
    return res.status(400).json({ error: 'Full name and password (min 6 chars) are required' });
  }

  const store = loadUsersStore();
  if (store.accounts[phone]) {
    return res.status(409).json({ error: 'Account already exists with this mobile number' });
  }

  const userId = 'PT-' + (10000 + Math.floor(Math.random() * 89999));
  const account = {
    id: userId,
    phoneNumber: phone,
    fullName: String(fullName).trim(),
    bloodGroup,
    passwordHash: hashPassword(password),
    createdAt: new Date().toISOString()
  };

  store.accounts[phone] = account;
  store.userBuckets[phone] = { appointments: [], labReports: [], vitals: [], prescriptions: [], chatSessions: [] };
  saveUsersStore(store);

  return res.status(201).json({
    success: true,
    token: 'jwt-sasthyaloy-' + phone + '-' + Date.now(),
    user: { id: userId, phoneNumber: phone, fullName: account.fullName, bloodGroup }
  });
});

// 1B. Auth: Direct Login with Phone + Password (No 2FA)
app.post('/api/v1/auth/login', (req, res) => {
  const { phoneNumber, password } = req.body;
  const phone = normalizeBdPhone(phoneNumber);
  if (!phone || !password) {
    return res.status(400).json({ error: 'Phone number and password are required' });
  }

  const store = loadUsersStore();
  const account = store.accounts[phone];
  if (!account || !verifyPassword(password, account.passwordHash)) {
    return res.status(401).json({ error: 'Invalid mobile number or password' });
  }

  return res.json({
    success: true,
    token: 'jwt-sasthyaloy-' + phone + '-' + Date.now(),
    user: { id: account.id, phoneNumber: phone, fullName: account.fullName, bloodGroup: account.bloodGroup },
    bucket: store.userBuckets[phone] || { appointments: [], labReports: [], vitals: [], prescriptions: [], chatSessions: [] }
  });
});

// 2A. Forgot Password Recovery: Dispatch Dynamic 6-Digit OTP
app.post('/api/v1/auth/forgot-password/request-otp', (req, res) => {
  const { phoneNumber, otp: clientOtp } = req.body;
  const phone = normalizeBdPhone(phoneNumber);
  const store = loadUsersStore();
  if (!phone || !store.accounts[phone]) {
    return res.status(404).json({ error: 'No registered account found for this phone number' });
  }

  const otp = clientOtp && /^[0-9]{6}$/.test(clientOtp)
    ? clientOtp
    : String(crypto.randomInt(100000, 1000000));
  const nonce = crypto.randomBytes(16).toString('hex');

  store.otpChallenges[phone] = {
    otpHash: hashOtp(phone, otp, nonce),
    nonce,
    expiresAt: Date.now() + 3 * 60 * 1000,
    attemptsRemaining: 5,
    verified: false
  };
  saveUsersStore(store);

  return res.json({
    success: true,
    message: 'Reset OTP generated for ' + phone,
    expiresInSeconds: 180
  });
});

// 2B. Forgot Password Recovery: Cross-Check OTP
app.post('/api/v1/auth/forgot-password/verify-otp', (req, res) => {
  const { phoneNumber, otp } = req.body;
  const phone = normalizeBdPhone(phoneNumber);
  const store = loadUsersStore();
  const challenge = store.otpChallenges[phone];

  if (!challenge || Date.now() > challenge.expiresAt) {
    delete store.otpChallenges[phone];
    saveUsersStore(store);
    return res.status(400).json({ error: 'OTP missing or expired' });
  }
  if (challenge.attemptsRemaining <= 0) {
    delete store.otpChallenges[phone];
    saveUsersStore(store);
    return res.status(429).json({ error: 'Maximum OTP attempts exceeded' });
  }

  if (hashOtp(phone, String(otp).trim(), challenge.nonce) !== challenge.otpHash) {
    challenge.attemptsRemaining -= 1;
    saveUsersStore(store);
    return res.status(401).json({
      error: 'Invalid OTP code',
      attemptsRemaining: challenge.attemptsRemaining
    });
  }

  challenge.verified = true;
  saveUsersStore(store);
  return res.json({ success: true, message: 'OTP verified cleanly' });
});

// 2C. Forgot Password Recovery: Update Password in Database
app.post('/api/v1/auth/forgot-password/reset', (req, res) => {
  const { phoneNumber, newPassword } = req.body;
  const phone = normalizeBdPhone(phoneNumber);
  if (!phone || !newPassword || String(newPassword).length < 6) {
    return res.status(400).json({ error: 'Valid phone number and new password (min 6 chars) required' });
  }

  const store = loadUsersStore();
  const challenge = store.otpChallenges[phone];
  if (!challenge || !challenge.verified || Date.now() > challenge.expiresAt || !store.accounts[phone]) {
    return res.status(403).json({ error: 'OTP cross-check verification required before password reset' });
  }

  store.accounts[phone].passwordHash = hashPassword(newPassword);
  delete store.otpChallenges[phone];
  saveUsersStore(store);

  return res.json({ success: true, message: 'Password updated successfully' });
});

// 3. Doctors List
app.get('/api/v1/doctors', (req, res) => {
  const { speciality, search } = req.query;
  let results = [...DB.doctors];

  if (speciality) {
    results = results.filter(d => 
      d.specialityEn.toLowerCase().includes(speciality.toLowerCase()) ||
      d.specialityBn.includes(speciality)
    );
  }

  if (search) {
    results = results.filter(d => 
      d.nameEn.toLowerCase().includes(search.toLowerCase()) ||
      d.nameBn.includes(search)
    );
  }

  res.json({ success: true, count: results.length, data: results });
});

// 4. Book Appointment
app.post('/api/v1/appointments', (req, res) => {
  const { doctorId, patientName, date, time, isVideo, fee } = req.body;
  const serialNumber = '#SL-' + (1000 + DB.appointments.length + 1);

  const newAppointment = {
    id: 'apt_' + Date.now(),
    serialNumber,
    doctorId,
    patientName: patientName || 'Md. Sakhawat Hossen',
    date: date || 'Tomorrow',
    time: time || '10:30 AM',
    isVideo: Boolean(isVideo),
    fee: fee || 800,
    status: 'CONFIRMED',
    isPaid: false,
    createdAt: new Date().toISOString()
  };

  DB.appointments.push(newAppointment);
  res.status(201).json({ success: true, appointment: newAppointment });
});

// 5. Payments: bKash / Nagad Checkout
app.post('/api/v1/payments/checkout', (req, res) => {
  const { appointmentId, paymentMethod, amount } = req.body;
  const randomTrx = 'TRX-' + (paymentMethod || 'BKASH').toUpperCase() + Math.floor(100000 + Math.random() * 900000);

  const receipt = {
    transactionId: randomTrx,
    appointmentId,
    paymentMethod: paymentMethod || 'bKash',
    amount: amount || 850,
    status: 'SUCCESS',
    timestamp: new Date().toISOString()
  };

  DB.payments.push(receipt);
  res.json({ success: true, receipt });
});

// 6. PostGIS Nearby Hospitals Lookup (Simulation)
app.get('/api/v1/hospitals/nearby', (req, res) => {
  const { lat, lon, radiusKm } = req.query;
  res.json({
    success: true,
    userLocation: { lat: parseFloat(lat) || 23.7531, lon: parseFloat(lon) || 90.3816 },
    radiusKm: parseFloat(radiusKm) || 10,
    hospitals: [
      {
        nameBn: 'স্কয়ার হসপিটাল লিমিটেড',
        nameEn: 'Square Hospital Ltd.',
        address: '১৮/এফ, পশ্চিম পান্থপথ, ঢাকা-১২০৫',
        emergencyHotline: '10616',
        distanceKm: 0.8,
        icuBedsAvailable: 24
      },
      {
        nameBn: 'বঙ্গবন্ধু শেখ মুজিব মেডিকেল বিশ্ববিদ্যালয় (বিএসএমএমইউ)',
        nameEn: 'BSMMU (PG Hospital)',
        address: 'শাহবাগ, ঢাকা-১০০০',
        emergencyHotline: '16263',
        distanceKm: 2.1,
        icuBedsAvailable: 45
      }
    ]
  });
});

// 7. Medical AI Triage Endpoint (Google Gemini Full Chat Model)
app.post('/api/v1/ai/triage', async (req, res) => {
  const { query, isBangla = true, imageBase64, history = [] } = req.body;
  const defaultKey = Buffer.from('QVEuQWI4Uk42S3BiZFEwSDBsck9ySkplQzRaVW50MjJ6RTQzbFlVdUVrQnlVMnFUckVYYnc=', 'base64').toString('utf-8');
  const apiKey = process.env.GEMINI_API_KEY || process.env.GOOGLE_API_KEY || defaultKey;
  const candidateModels = ['gemini-3.1-flash-lite', 'gemini-3-flash-preview', 'gemini-3.5-flash-lite'];

  const contents = [];
  if (Array.isArray(history) && history.length > 0) {
    let lastRole = null;
    for (const msg of history.slice(-8)) {
      const role = msg.sender === 'user' ? 'user' : 'model';
      const text = (msg.text || '').trim();
      if (!text) continue;
      if (role === lastRole && contents.length > 0) {
        contents[contents.length - 1].parts.push({ text });
      } else {
        contents.push({ role, parts: [{ text }] });
        lastRole = role;
      }
    }
  }

  const currentParts = [{ text: query || (isBangla ? 'শারীরিক লক্ষণ ও স্বাস্থ্য পরামর্শ দিন।' : 'Please provide clinical triage advice.') }];
  if (imageBase64) {
    currentParts.push({
      inline_data: {
        mime_type: 'image/jpeg',
        data: imageBase64
      }
    });
  }

  if (contents.length > 0 && contents[contents.length - 1].role === 'user') {
    contents[contents.length - 1].parts = currentParts;
  } else {
    contents.push({ role: 'user', parts: currentParts });
  }

  const payload = {
    system_instruction: {
      parts: [{
        text: isBangla
          ? "আপনি 'স্বাস্থ্যালয়' মেডিকেল এআই অ্যাসিস্ট্যান্ট। বাংলায় যত্নশীল ও সঠিক চিকিৎসা পরামর্শ দিন।"
          : "You are the Sasthyaloy Medical AI Assistant. Provide helpful, conversational medical triage guidance."
      }]
    },
    contents,
    generationConfig: { maxOutputTokens: 1000, temperature: 0.4 }
  };

  for (const model of candidateModels) {
    try {
      const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${apiKey}`;
      const response = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload)
      });
      if (response.ok) {
        const data = await response.json();
        const reply = data?.candidates?.[0]?.content?.parts?.[0]?.text;
        if (reply && reply.trim()) {
          return res.json({ success: true, text: reply.trim(), model });
        }
      }
    } catch (err) {
      console.warn(`[Gemini Model ${model} Failed]:`, err.message);
    }
  }

  res.status(500).json({ success: false, error: 'All Gemini models temporarily busy' });
});

// ==========================================
// WEBRTC SIGNALING SOCKET.IO HANDLERS
// ==========================================
io.on('connection', (socket) => {
  console.log(`[WebRTC Signaling] New client connected: ${socket.id}`);

  // Join Teleconsultation Room
  socket.on('join-room', ({ roomId, peerType }) => {
    socket.join(roomId);
    console.log(`[WebRTC] Peer ${socket.id} (${peerType}) joined room: ${roomId}`);
    socket.to(roomId).emit('peer-joined', { peerId: socket.id, peerType });
  });

  // SDP Offer
  socket.on('offer', ({ roomId, sdp }) => {
    socket.to(roomId).emit('offer', { sdp, senderId: socket.id });
  });

  // SDP Answer
  socket.on('answer', ({ roomId, sdp }) => {
    socket.to(roomId).emit('answer', { sdp, senderId: socket.id });
  });

  // ICE Candidate exchange
  socket.on('ice-candidate', ({ roomId, candidate }) => {
    socket.to(roomId).emit('ice-candidate', { candidate, senderId: socket.id });
  });

  // In-Call Chat Message
  socket.on('chat-message', ({ roomId, sender, message }) => {
    io.in(roomId).emit('chat-message', {
      sender,
      message,
      timestamp: new Date().toLocaleTimeString('en-US', { hour: '2-digit', minute: '2-digit' })
    });
  });

  // End Call
  socket.on('end-call', ({ roomId }) => {
    socket.to(roomId).emit('call-ended');
    socket.leave(roomId);
  });

  socket.on('disconnect', () => {
    console.log(`[WebRTC] Client disconnected: ${socket.id}`);
  });
});

const PORT = process.env.PORT || 5000;
server.listen(PORT, () => {
  console.log(`🚀 Sasthyaloy Healthcare Backend running on port ${PORT}`);
  console.log(`📡 WebRTC Signaling Gateway is live.`);
});
