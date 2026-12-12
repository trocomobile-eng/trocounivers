import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { execSync } from "node:child_process";

// Tampon de version : la construction ajoute dist/version.json, qui dit de quel enregistrement git vient le site en
// ligne et s'il a été construit avec des modifications non enregistrées. publier.sh (à la racine du dépôt) s'en sert
// pour ne jamais effacer du site le travail de l'autre.
function tamponVersion() {
  const git = (commande) => {
    try { return execSync(commande, { stdio: ["ignore", "pipe", "ignore"] }).toString().trim(); } catch { return ""; }
  };
  return {
    name: "tampon-version",
    apply: "build",
    generateBundle() {
      const racine = git("git rev-parse --show-toplevel");
      const modifie = racine !== "" &&
        git(`git -C "${racine}" status --porcelain --untracked-files=no -- . ":(exclude).firebase"`) !== "";
      const tampon = {
        commit: git("git rev-parse HEAD") || "inconnu",
        branche: git("git rev-parse --abbrev-ref HEAD") || "inconnue",
        modifie,
        construit: new Date().toISOString(),
      };
      this.emitFile({ type: "asset", fileName: "version.json", source: JSON.stringify(tampon, null, 2) + "\n" });
    },
  };
}

export default defineConfig({
  plugins: [
    react(),
    tamponVersion(),
  ],
  server: {
    port: 5173,
    proxy: {
      "/api": "http://localhost:3001",
      "/uploads": "http://localhost:3001",
    },
  },
  build: {
    rollupOptions: {
      output: {
        manualChunks: (id) => {
          // Map libraries (check first to avoid circular deps)
          if (id.includes('node_modules/leaflet') && !id.includes('react-leaflet')) {
            return 'maps';
          }
          
          // React libraries
          if (id.includes('react-leaflet')) {
            return 'maps-react';
          }
          
          // Vendor chunks
          if (id.includes('node_modules/react') || 
              id.includes('node_modules/react-dom') || 
              id.includes('node_modules/react-router-dom')) {
            return 'vendor';
          }
          
          // Firebase chunks
          if (id.includes('node_modules/firebase') || 
              id.includes('firebase/')) {
            return 'firebase';
          }
          
          // UI libraries
          if (id.includes('node_modules/framer-motion') || 
              id.includes('node_modules/lucide-react')) {
            return 'ui';
          }
        }
      }
    },
    chunkSizeWarningLimit: 1000,
  },
});
