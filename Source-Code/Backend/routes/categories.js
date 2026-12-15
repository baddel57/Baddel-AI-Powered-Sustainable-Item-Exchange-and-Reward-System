const express = require('express');
const router = express.Router();
const db = require('../db');

// Get all furniture categories
router.get('/', async (req, res) => {
    try {
        const result = await db.query(
            'SELECT category_id, category_name FROM categories WHERE category_id IN (1, 2, 3) ORDER BY category_id'
        );

        res.status(200).json(result.rows);

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Failed to retrieve categories'
        });
    }
});

// Get a specific furniture category
router.get('/:id', async (req, res) => {
    try {
        const categoryId = Number(req.params.id);

        if (!Number.isInteger(categoryId) ||
            categoryId <= 0 ||
            categoryId > 2147483647) {
            return res.status(400).json({
                message: 'Invalid category ID'
            });
        }

        const result = await db.query(
            'SELECT category_id, category_name FROM categories WHERE category_id = $1',
            [categoryId]
        );

        if (result.rows.length === 0) {
            return res.status(404).json({
                message: 'Category not found'
            });
        }

        res.status(200).json(result.rows[0]);

    } catch (error) {
        console.error(error.message);

        res.status(500).json({
            message: 'Failed to retrieve category'
        });
    }
});

module.exports = router;