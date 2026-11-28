const express = require('express');
const router = express.Router();
const { verifyToken, requireRole } = require('../middleware/auth');
const {
    getIncidents,
    getIncidentById,
    updateIncidentStatus
} = require('../controllers/incidentController');

router.get('/', verifyToken, requireRole('RescueTeam', 'Admin'), getIncidents);
router.get('/:id', verifyToken, requireRole('RescueTeam', 'Admin'), getIncidentById);
router.patch('/:id/status', verifyToken, requireRole('RescueTeam', 'Admin'), updateIncidentStatus);

module.exports = router;
