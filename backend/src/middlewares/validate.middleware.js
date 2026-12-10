function validate(schema, source = 'body') {
  return (req, res, next) => {
    const input = source === 'query' ? req.query : source === 'params' ? req.params : req.body;
    const { error, value } = schema.validate(input, { abortEarly: false, stripUnknown: false });
    if (error) return res.status(400).json({ error: error.details.map((detail) => detail.message) });
    if (source === 'query') req.query = value;
    else if (source === 'params') req.params = value;
    else req.body = value;
    return next();
  };
}

module.exports = validate;