// 02-seed.js: fictitious reviews, likes and counters for the 8 products of the PostgreSQL seed (V3).
// Runs right after 01-init.js, only on the first start with an empty volume.
//
// Assumes products 1..8 from the PostgreSQL seed. The data is deterministic: every rebuild gives
// the same documents (only the dates move, because they are relative to "now"). The counters in
// product_stats are computed from the documents inserted here, so they always match.

const DAY = 24 * 60 * 60 * 1000;
const HOUR = 60 * 60 * 1000;

const visitorId = (n) => "visitor-" + String(n).padStart(5, "0");

const positive = [
  "Chegou rápido e funciona muito bem.",
  "Ótimo custo-benefício, recomendo.",
  "Superou as expectativas!",
  "Qualidade excelente, comprarei de novo.",
  "Muito bom, exatamente como na foto.",
];
const neutral = [
  "Cumpre o que promete, sem surpresas.",
  "É bom, mas esperava um pouco mais.",
  "Razoável pelo preço.",
];
const negative = [
  "Não gostei muito, o acabamento é simples.",
  "Abaixo do esperado, não recomendo.",
  "Veio com um defeito pequeno.",
];

// Target average rating per product (index 0 = product 1), so the averages are different.
const quality = [4.6, 3.9, 4.4, 3.2, 4.8, 4.1, 3.6, 4.0];

const reviews = [];
const likes = [];
const stats = [];

for (let product = 1; product <= 8; product++) {
  const nReviews = 12 + ((product * 7) % 29);    // 18 to 40 reviews
  const nLikes   = 40 + ((product * 53) % 361);  // 50 to 358 likes
  let ratingSum = 0;

  for (let k = 0; k < nReviews; k++) {
    // 7 and 997 are coprime, so the reviewers of one product never repeat
    const reviewer = visitorId(((k * 7 + product) % 997) + 1);
    const noise = ((k * 37 + product * 11) % 5) - 2;                     // -2..2
    const rating = Math.min(5, Math.max(1, Math.round(quality[product - 1] + noise * 0.8)));
    const pool = rating >= 4 ? positive : rating === 3 ? neutral : negative;

    ratingSum += rating;
    reviews.push({
      product_id: NumberInt(product),
      visitor_id: reviewer,
      rating: NumberInt(rating),
      comment: pool[(k + product) % pool.length],
      created_at: new Date(Date.now() - ((k * 13 + product * 5) % 180) * DAY - ((k * 7) % 24) * HOUR),
    });
  }

  for (let k = 0; k < nLikes; k++) {
    likes.push({
      product_id: NumberInt(product),
      visitor_id: visitorId(k + 1),                                      // distinct visitors per product
      created_at: new Date(Date.now() - ((k * 11 + product * 3) % 180) * DAY - ((k * 5) % 24) * HOUR),
    });
  }

  stats.push({
    _id: NumberInt(product),
    likes_count: NumberInt(nLikes),
    reviews_count: NumberInt(nReviews),
    rating_sum: NumberInt(ratingSum),
    updated_at: new Date(),
  });
}

db.product_reviews.insertMany(reviews);
db.product_likes.insertMany(likes);
db.product_stats.insertMany(stats);