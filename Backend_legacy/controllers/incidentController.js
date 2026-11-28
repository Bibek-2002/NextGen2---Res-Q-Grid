const Incident = require('../models/Incident');

const ALLOWED_STATUS = ['Open', 'InProgress', 'Resolved'];

async function getIncidents(req, res) {
    try {
        const { status } = req.query;
        const filter = {};
        if (status) filter.status = status;

        const incidents = await Incident.find(filter)
            .populate('relatedReports')
            .sort({ priority: -1, updatedAt: -1 });

        res.status(200).json(incidents);
    } catch (err) {
        res.status(500).json({ message: err.message });
    }
}

async function getIncidentById(req, res) {
    try {
        const incident = await Incident.findById(req.params.id).populate('relatedReports');
        if (!incident) return res.status(404).json({ message: 'Incident not found' });
        res.status(200).json(incident);
    } catch (err) {
        res.status(500).json({ message: err.message });
    }
}

async function updateIncidentStatus(req, res) {
    try {
        const { status } = req.body;
        if (!ALLOWED_STATUS.includes(status)) {
            return res.status(400).json({
                message: `status must be one of: ${ALLOWED_STATUS.join(', ')}`
            });
        }

        const incident = await Incident.findById(req.params.id);
        if (!incident) return res.status(404).json({ message: 'Incident not found' });

        const previous = incident.status;
        incident.status = status;
        incident.timeline.push({
            actor: req.user.role,
            action: `Status changed from ${previous} to ${status}`
        });
        await incident.save();

        const populated = await Incident.findById(incident._id).populate('relatedReports');
        const io = req.app.get('io');
        if (io) io.emit('incident-updated', populated);

        res.status(200).json({ message: 'Incident status updated', incident: populated });
    } catch (err) {
        res.status(500).json({ message: err.message });
    }
}

module.exports = { getIncidents, getIncidentById, updateIncidentStatus };
