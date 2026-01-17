const jwt = require("jsonwebtoken");

var secretKey = require("../config/config").secretKey;

// Change RS256 to HS256 or remove algorithm (defaults to HS256)
jwt.sign(
  { foo: "bar" },
  secretKey,
  { algorithm: "HS256" },
  function (err, token) {
    if (err) {
      console.error("JWT Error:", err);
    } else {
      console.log(token);
    }
  },
);
