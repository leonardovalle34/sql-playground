// 01-init.js: creates the collections, validation rules and indexes for product reviews and likes.
// The MongoDB image runs this file only once, on the first start with an empty volume,
// against the database named in MONGO_INITDB_DATABASE.
//
// There is no login: a visitor is identified by a visitor_id that the API generates (a random
// UUID) and keeps in a cookie. product_id is a plain reference to PostgreSQL: MongoDB does not
// check that the product exists, so the API must validate it.

// ---------- Reviews: one document per review ----------
db.createCollection("product_reviews", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["product_id", "visitor_id", "rating", "created_at"],
      properties: {
        product_id: { bsonType: ["int", "long"], minimum: 1 },
        visitor_id: { bsonType: "string", minLength: 1, maxLength: 64 },
        rating:     { bsonType: "int", minimum: 1, maximum: 5 },
        comment:    { bsonType: "string", maxLength: 2000 },
        created_at: { bsonType: "date" }
      }
    }
  }
});

// List the reviews of a product, newest first.
db.product_reviews.createIndex({ product_id: 1, created_at: -1 });

// A visitor can review a product only once.
db.product_reviews.createIndex({ product_id: 1, visitor_id: 1 }, { unique: true });

// ---------- Likes: one document per like, on the product (separate collection) ----------
db.createCollection("product_likes", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["product_id", "visitor_id", "created_at"],
      properties: {
        product_id: { bsonType: ["int", "long"], minimum: 1 },
        visitor_id: { bsonType: "string", minLength: 1, maxLength: 64 },
        created_at: { bsonType: "date" }
      }
    }
  }
});

// A visitor can like a product only once. This index also serves queries by product_id.
db.product_likes.createIndex({ product_id: 1, visitor_id: 1 }, { unique: true });

// ---------- Stats: one summary document per product (the _id is the PostgreSQL product id) ----------
// Counters are updated by the API with $inc, so reading them never scans reviews or likes.
// Average rating = rating_sum / reviews_count, calculated when read.
db.createCollection("product_stats", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["_id", "likes_count", "reviews_count", "rating_sum"],
      properties: {
        _id:           { bsonType: ["int", "long"], minimum: 1 },
        likes_count:   { bsonType: ["int", "long"], minimum: 0 },
        reviews_count: { bsonType: ["int", "long"], minimum: 0 },
        rating_sum:    { bsonType: ["int", "long"], minimum: 0 },
        updated_at:    { bsonType: "date" }
      }
    }
  }
});