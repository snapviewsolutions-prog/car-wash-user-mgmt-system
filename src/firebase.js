import { initializeApp } from "firebase/app";
import { getFirestore } from "firebase/firestore";

const firebaseConfig = {
  apiKey: "AIzaSyCZlGTd-0bMf14dHYMEbk9HuknV-j3Sxpw",
  authDomain: "car-wash-eff3a.firebaseapp.com",
  projectId: "car-wash-eff3a",
  storageBucket: "car-wash-eff3a.firebasestorage.app",
  messagingSenderId: "213302108129",
  appId: "1:213302108129:web:7de2d60051036ea58bbca0"
};

const app = initializeApp(firebaseConfig);
export const db = getFirestore(app);
