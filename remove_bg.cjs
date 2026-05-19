const Jimp = require('jimp');

async function removeBackground() {
    console.log("Starting background removal...");
    const image = await Jimp.read('src/assets/khalid_logo.png');

    image.scan(0, 0, image.bitmap.width, image.bitmap.height, function (x, y, idx) {
        const red = this.bitmap.data[idx + 0];
        const green = this.bitmap.data[idx + 1];
        const blue = this.bitmap.data[idx + 2];

        // Check if pixel is white or very close to white
        if (red > 240 && green > 240 && blue > 240) {
            this.bitmap.data[idx + 3] = 0; // Set alpha to 0 (transparent)
        }
    });

    await image.writeAsync('src/assets/khalid_logo.png');
    console.log("Background removed successfully!");
}

removeBackground().catch(console.error);
