/** @type {import('next').NextConfig} */
const nextConfig = {
  poweredByHeader: false,
  // Allow large pages (PDF generation can produce large bundles)
  serverExternalPackages: [
    "@react-pdf/renderer",
    "pdfmake",
    "html2canvas",
    "jspdf",
  ],
  // Add empty turbopack config to silence the warning since we use a custom webpack config
  turbopack: {},
  devIndicators: false,

  // 👇 ADD THIS REWRITES BLOCK 👇
  async rewrites() {
    const backendUrl =
      process.env.BACKEND_API_URL ||
      process.env.NEXT_PUBLIC_APP_BASE_URL ||
      'http://localhost:5000';
    return [
      {
        source: '/backend-api/:path*',
        destination: `${backendUrl}/:path*`, 
      },
    ];
  },
  // 👆 END OF REWRITES BLOCK 👆

  async headers() {
    return [
      {
        // Apply CORS + Cross-Origin-Resource-Policy to ALL routes.
        source: "/:path*",
        headers: [
          {
            key: "Access-Control-Allow-Origin",
            value: "*",
          },
          {
            key: "Access-Control-Allow-Methods",
            value: "GET,OPTIONS,PATCH,DELETE,POST,PUT",
          },
          {
            key: "Access-Control-Allow-Headers",
            value: "X-CSRF-Token, X-Requested-With, Accept, Accept-Version, Content-Length, Content-MD5, Content-Type, Date, X-Api-Version",
          },
          {
            key: "Cross-Origin-Resource-Policy",
            value: "cross-origin",
          },
        ],
      },
      {
        source: "/fonts/:path*",
        headers: [
          {
            key: "Cache-Control",
            value: "public, max-age=31536000, immutable",
          },
        ],
      },
      {
        source: "/:all*(webp|png|jpg|jpeg|svg|ico|woff|woff2|otf|ttf)",
        headers: [
          {
            key: "Cache-Control",
            value: "public, max-age=31536000, immutable",
          },
        ],
      },
    ];
  },

  webpack: (config, { isServer }) => {
    // ─── Fix canvas / pdfjs-dist on server ───────────────────────────────
    if (isServer) {
      config.externals = [
        ...(config.externals || []),
        "canvas",
        "pdfjs-dist",
      ];
    }

    // ─── Silence "Critical dependency" warnings from pdfjs-dist ──────────
    config.module = config.module || {};
    config.module.exprContextCritical = false;

    // ─── Handle binary/asset files ────────────────────────────────────────
    config.module.rules = config.module.rules || [];
    config.module.rules.push(
      {
        test: /\.(wav|mp3|ogg)$/,
        type: "asset/resource",
      },
      {
        test: /\.node$/,
        use: "node-loader",
      }
    );

    return config;
  },
};

export default nextConfig;
