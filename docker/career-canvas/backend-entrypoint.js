import express from "express";
import cors from "cors";
import dotenv from "dotenv";
import cookieParser from "cookie-parser";
import swaggerUi from "swagger-ui-express";
import swaggerSpec from "./backend/utils/swagger.js";
import connectDB from "./backend/utils/db.js";
import helmet from "helmet";
import rateLimit from "express-rate-limit";
import mongoSanitize from "express-mongo-sanitize";
import morgan from "morgan";
import { readFileSync } from "node:fs";

// Import existing Career Canvas API routes
import userRoute from "./backend/routes/user.route.js";
import companyRoute from "./backend/routes/company.route.js";
import jobRoute from "./backend/routes/job.route.js";
import applicationRoute from "./backend/routes/application.route.js";

// Load environment variables injected into the container
dotenv.config();

const app = express();
const PORT = process.env.PORT || 8000;

// Build MongoDB URI using existing environment variable
// or credentials mounted by Secrets Store CSI Driver.
const buildMongoUri = () => {
    // Preserve existing Docker configuration
    if (process.env.MONGO_URI) {
        return process.env.MONGO_URI;
    }

    // Kubernetes CSI-mounted secret directory
    const secretDir =
        process.env.MONGO_SECRET_DIR || "/mnt/secrets-store";

    const readSecret = (filename) =>
        readFileSync(`${secretDir}/${filename}`, "utf8").trim();

    const username = encodeURIComponent(readSecret("username"));
    const password = encodeURIComponent(readSecret("password"));
    const database = encodeURIComponent(readSecret("database"));
    const authSource = encodeURIComponent(readSecret("authSource"));

    // MongoDB replica-set members inside Kubernetes
    const hosts = [
        "mongodb-0.mongodb-headless.mongodb.svc.cluster.local:27017",
        "mongodb-1.mongodb-headless.mongodb.svc.cluster.local:27017",
        "mongodb-2.mongodb-headless.mongodb.svc.cluster.local:27017"
    ].join(",");

    return `mongodb://${username}:${password}@${hosts}/${database}?authSource=${authSource}&replicaSet=rs0`;
};

// CORS configuration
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

// Request parsing and cookies
app.use(express.json());
app.use(express.urlencoded({ extended: true }));
app.use(cookieParser());

// Security headers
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

// MongoDB query sanitization
app.use(mongoSanitize());

// Rate limiting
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

// HTTP request logging
app.use(morgan("combined"));

// Health endpoint for Docker and Kubernetes probes
app.get("/health", (req, res) => {
    res.status(200).json({
        status: "healthy",
        service: "career-canvas-backend"
    });
});

// Swagger documentation
app.use("/api-docs", swaggerUi.serve, swaggerUi.setup(swaggerSpec));

// API routes
app.use("/api/v1/user", userRoute);
app.use("/api/v1/company", companyRoute);
app.use("/api/v1/job", jobRoute);
app.use("/api/v1/application", applicationRoute);

// Connect to database before accepting requests
try {
    process.env.MONGO_URI = buildMongoUri();

    console.log("MongoDB connection configuration loaded.");

    await connectDB();

    app.listen(PORT, "0.0.0.0", () => {
        console.log(`Career Canvas API running on port ${PORT}`);
    });
} catch (error) {
    // Never log the MongoDB URI or secret values
    console.error("Backend startup failed:", error.message);
    process.exit(1);
}
