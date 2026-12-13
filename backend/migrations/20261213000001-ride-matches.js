module.exports = {
  async up(db, t) {
    await db.createTable('ride_matches', {
      id: { type: t.UUID, primaryKey: true },
      passenger_id: { type: t.UUID, allowNull: false },
      itinerary: { type: t.JSON, allowNull: false },
      status: { type: t.STRING(24), allowNull: false },
      booking_id: { type: t.UUID },
      created_at: { type: t.DATE(3), allowNull: false },
      updated_at: { type: t.DATE(3), allowNull: false },
    });
    for (const column of ['offered_price', 'driver_price', 'accepted_price']) {
      await db.changeColumn('bookings', column, { type: t.DECIMAL(12, 2), allowNull: true });
    }
    if (!(await db.describeTable('bookings')).offer_location) {
      await db.addColumn('bookings', 'offer_location', { type: t.JSON });
    }
    const indexes = await db.showIndex('bookings');
    if (!indexes.some(i => i.name === 'booking_match_group')) {
      await db.addIndex('bookings', ['request_group', 'passenger_id'], { name: 'booking_match_group' });
    }
  },
};
