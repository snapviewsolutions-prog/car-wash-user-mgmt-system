const fs = require('fs');
const { createCanvas, loadImage } = require('canvas');

async function removeBackground() {
    try {
        console.log("Loading image...");
        const image = await loadImage('src/assets/khalid_logo.png');

        const canvas = createCanvas(image.width, image.height);
        const ctx = canvas.getContext('2d');

        ctx.drawImage(image, 0, 0);

        const imageData = ctx.getImageData(0, 0, canvas.width, canvas.height);
        const data = imageData.data;

        // Remove white background and slight anti-aliasing artifacts
        for (let i = 0; i < data.length; i += 4) {
            const r = data[i];
            const g = data[i + 1];
            const b = data[i + 2];

            // If pixel is very close to white, make it transparent
            if (r > 235 && g > 235 && b > 235) {
                data[i + 3] = 0; // Alpha
            }
        }

        ctx.putImageData(imageData, 0, 0);

        const buffer = canvas.toBuffer('image/png');
        fs.writeFileSync('src/assets/khalid_logo.png', buffer);
        console.log("Background successfully removed!");

    } catch (err) {
        console.error("Error processing image:", err);
    }
}

removeBackground();
