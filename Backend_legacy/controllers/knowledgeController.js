const LocalKnowledge = require('../models/LocalKnowledge');

async function addKnowledge(req, res) {
    try {
        const { category, description, location, village } = req.body;

        if (!category || !description) {
            return res.status(400).json({ message: 'category and description are required' });
        }

        const villageKey = village || null;
        const filter = { category, village: villageKey };

        const existing = await LocalKnowledge.findOne(filter);
        let entry;
        let created = false;

        if (existing) {
            existing.description = description;
            if (location) existing.location = location;
            existing.submittedBy = req.user.id;
            existing.lastUpdated = new Date();
            entry = await existing.save();
        } else {
            entry = await LocalKnowledge.create({
                category,
                description,
                location,
                village: villageKey,
                submittedBy: req.user.id,
                lastUpdated: new Date()
            });
            created = true;
        }

        res.status(created ? 201 : 200).json({
            message: created ? 'Knowledge entry added' : 'Knowledge entry updated',
            entry
        });
    } catch (err) {
        res.status(500).json({ message: err.message });
    }
}

async function getKnowledge(req, res) {
    try {
        const { village, category } = req.query;
        const filter = {};
        if (village) filter.village = village;
        if (category) filter.category = category;

        const entries = await LocalKnowledge.find(filter).sort({ lastUpdated: -1 });
        res.status(200).json(entries);
    } catch (err) {
        res.status(500).json({ message: err.message });
    }
}

module.exports = { addKnowledge, getKnowledge };
