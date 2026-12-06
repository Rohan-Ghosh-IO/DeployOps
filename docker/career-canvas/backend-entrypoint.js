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

// Import existing Career Canvas API routes
import userRoute from "./backend/routes/user.route.js";
import companyRoute from "./backend/routes/company.route.js";
import jobRoute from "./backend/routes/job.route.js";
import applicationRoute from "./backend/routes/application.route.js";

// Load environment variables injected into the container
dotenv.config();

const app = express();
const PORT = process.env.PORT || 8000;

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
connectDB()
    .then(() => {
        app.listen(PORT, "0.0.0.0", () => {
            console.log(`Career Canvas API running on port ${PORT}`);
        });
    })
    .catch((error) => {
        console.error("MongoDB connection failed:", error);
        process.exit(1);
    });
