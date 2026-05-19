const fs = require('fs');
const { createCanvas, loadImage } = require('canvas');

async function removeBackgroundFloodFill() {
    try {
        console.log("Loading image...");
        const image = await loadImage('src/assets/khalid_logo.png');

        const canvas = createCanvas(image.width, image.height);
        const ctx = canvas.getContext('2d');

        ctx.drawImage(image, 0, 0);

        const imageData = ctx.getImageData(0, 0, canvas.width, canvas.height);
        const data = imageData.data;

        const w = canvas.width;
        const h = canvas.height;
        const visited = new Uint8Array(w * h);

        // Start flood fill from the 4 corners
        const stack = [[0, 0], [w - 1, 0], [0, h - 1], [w - 1, h - 1]];

        function isWhite(r, g, b) {
            return r > 240 && g > 240 && b > 240;
        }

        while (stack.length > 0) {
            const [x, y] = stack.pop();
            if (x < 0 || x >= w || y < 0 || y >= h) continue;

            const idx = y * w + x;
            if (visited[idx]) continue;
            visited[idx] = 1;

            const px = idx * 4;
            const r = data[px];
            const g = data[px + 1];
            const b = data[px + 2];

            if (isWhite(r, g, b) || data[px + 3] === 0) {
                data[px + 3] = 0; // Set alpha to 0

                // Add neighbors to stack
                stack.push([x + 1, y]);
                stack.push([x - 1, y]);
                stack.push([x, y + 1]);
                stack.push([x, y - 1]);
            }
        }

        ctx.putImageData(imageData, 0, 0);
        fs.writeFileSync('src/assets/khalid_logo.png', canvas.toBuffer('image/png'));
        console.log("Flood fill background removal done. White text should be preserved!");

    } catch (err) {
        console.error("Error:", err);
    }
}

removeBackgroundFloodFill();
