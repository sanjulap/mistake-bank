const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');
const { notFound, errorHandler } = require('./middleware/errorHandler');

const app = express();

app.use(helmet());
app.use(cors());
app.use(express.json({ limit: '1mb' }));
if (process.env.NODE_ENV !== 'test') app.use(morgan(process.env.NODE_ENV === 'production' ? 'combined' : 'dev'));

app.get('/api/v1/health', (req, res) => {
  res.json({ status: 'ok', time: new Date().toISOString() });
});

app.use('/api/v1/auth', require('./routes/auth.routes'));
app.use('/api/v1/subjects', require('./routes/subject.routes'));
app.use('/api/v1/topics', require('./routes/topic.routes'));
app.use('/api/v1/mistakes', require('./routes/mistake.routes'));
app.use('/api/v1/reviews', require('./routes/review.routes'));
app.use('/api/v1/sync', require('./routes/sync.routes'));

app.use(notFound);
app.use(errorHandler);

module.exports = app;
