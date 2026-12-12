import swaggerUi from "swagger-ui-express";
import express from "express";
import cors from "cors";
import dotenv from "dotenv";
import cookieParser from "cookie-parser";
import helmet from "helmet";
import rateLimit from "express-rate-limit";
import mongoSanitize from "express-mongo-sanitize";
import morgan from "morgan";
import { readFileSync } from "node:fs";

// Load environment variables from .env when available.
dotenv.config();

const app = express();
const PORT = process.env.PORT || 8000;

// --------------------------------------------------
// Application secrets
// --------------------------------------------------

const loadApplicationSecrets = () => {
    const secretDir =
        process.env.APP_SECRET_DIR || "/mnt/secrets-store";

    const secretNames = [
        "JWT_SECRET_KEY",
        "CLOUD_NAME",
        "CLOUDINARY_API_KEY",
        "CLOUDINARY_API_SECRET"
    ];

    for (const name of secretNames) {
        // Preserve existing environment variables for Docker deployments.
        if (!process.env[name]) {
            process.env[name] = readFileSync(
                `${secretDir}/${name}`,
                "utf8"
            ).trim();
        }
    }
};

// Load application credentials before importing backend modules.
// Cloudinary reads its credentials during module initialization.
loadApplicationSecrets();

// --------------------------------------------------
// Dynamically import backend modules after secrets load
// --------------------------------------------------

const [
    { default: swaggerSpec },
    { default: connectDB },
    { default: userRoute },
    { default: companyRoute },
    { default: jobRoute },
    { default: applicationRoute }
] = await Promise.all([
    import("./backend/utils/swagger.js"),
    import("./backend/utils/db.js"),
    import("./backend/routes/user.route.js"),
    import("./backend/routes/company.route.js"),
    import("./backend/routes/job.route.js"),
    import("./backend/routes/application.route.js")
]);

// --------------------------------------------------
// MongoDB connection configuration
// --------------------------------------------------

const buildMongoUri = () => {
    // Preserve existing Docker configuration.
    if (process.env.MONGO_URI) {
        return process.env.MONGO_URI;
    }

    const secretDir =
        process.env.MONGO_SECRET_DIR || "/mnt/secrets-store";

    const readSecret = (filename) =>
        readFileSync(
            `${secretDir}/${filename}`,
            "utf8"
        ).trim();

    const username = encodeURIComponent(readSecret("username"));
    const password = encodeURIComponent(readSecret("password"));
    const database = encodeURIComponent(readSecret("database"));
    const authSource = encodeURIComponent(readSecret("authSource"));

    // MongoDB replica-set members inside Kubernetes.
    const hosts = [
        "mongodb-0.mongodb-headless.mongodb.svc.cluster.local:27017",
        "mongodb-1.mongodb-headless.mongodb.svc.cluster.local:27017",
        "mongodb-2.mongodb-headless.mongodb.svc.cluster.local:27017"
    ].join(",");

    return (
        `mongodb://${username}:${password}@${hosts}/${database}` +
        `?authSource=${authSource}&replicaSet=rs0`
    );
};

// --------------------------------------------------
// CORS configuration
// --------------------------------------------------

const corsOptions = {
    origin: [
        "http://localhost:5173",
        "http://localhost:3000",
        "https://career-canvas.onrender.com",
        "https://careercanvas.online",
        "https://www.careercanvas.online",
        "https://career-canvas-development.onrender.com",
        "https://career-canvas-old-ui.onrender.com"
    ],
    credentials: true
};

app.use(cors(corsOptions));

// --------------------------------------------------
// Request parsing and cookies
// --------------------------------------------------

app.use(express.json());
app.use(express.urlencoded({ extended: true }));
app.use(cookieParser());

// --------------------------------------------------
// Security headers
// --------------------------------------------------

app.use(
    helmet({
        contentSecurityPolicy: {
            directives: {
                defaultSrc: ["'self'"],
                connectSrc: [
                    "'self'",
                    "https://career-canvas.onrender.com",
                    "https://www.careercanvas.online",
                    "https://careercanvas.online",
                    "https://career-canvas-development.onrender.com",
                    "https://career-canvas-old-ui.onrender.com"
                ],
                imgSrc: ["'self'", "data:", "https:"],
                scriptSrc: ["'self'"],
                styleSrc: ["'self'", "'unsafe-inline'", "https:"],
                fontSrc: ["'self'", "https:", "data:"]
            }
        }
    })
);

// --------------------------------------------------
// MongoDB query sanitization
// --------------------------------------------------

app.use(mongoSanitize());

// --------------------------------------------------
// Rate limiting
// --------------------------------------------------

app.use(
    rateLimit({
        windowMs: 15 * 60 * 1000,
        max: 100,
        message: {
            success: false,
            message: "Too many requests, please try again later."
        }
    })
);

// --------------------------------------------------
// HTTP request logging
// --------------------------------------------------

app.use(morgan("combined"));

// --------------------------------------------------
// Health endpoint
// --------------------------------------------------

app.get("/health", (req, res) => {
    res.status(200).json({
        status: "healthy",
        service: "career-canvas-backend"
    });
});

// --------------------------------------------------
// Swagger documentation
// --------------------------------------------------

app.use(
    "/api-docs",
    swaggerUi.serve,
    swaggerUi.setup(swaggerSpec)
);

// --------------------------------------------------
// API routes
// --------------------------------------------------

app.use("/api/v1/user", userRoute);
app.use("/api/v1/company", companyRoute);
app.use("/api/v1/job", jobRoute);
app.use("/api/v1/application", applicationRoute);

// --------------------------------------------------
// Database connection and server startup
// --------------------------------------------------

try {
    process.env.MONGO_URI = buildMongoUri();

    console.log("MongoDB connection configuration loaded.");
    console.log("Application credentials loaded.");

    // Connect to MongoDB before accepting requests.
    await connectDB();

    app.listen(PORT, "0.0.0.0", () => {
        console.log(`Career Canvas API running on port ${PORT}`);
    });
} catch (error) {
    // Never log secret values or the MongoDB connection URI.
    console.error("Backend startup failed:", error.message);
    process.exit(1);
}
