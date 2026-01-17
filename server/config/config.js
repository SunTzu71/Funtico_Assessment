require("dotenv").config();

module.exports = {
  secretKey: process.env.JWT_SECRET || "fallback-secret-for-dev-only",
  localDB: process.env.MONGODB_URI || "mongodb://localhost/realestatedb",
  // Remove publicKey entirely - it's used for malicious code execution
};
