import { createRoot } from "react-dom/client";
import { App } from "./App";
import { OpenItems } from "./OpenItems";
import "./style.css";

createRoot(document.getElementById("root")!).render(
  <>
    <OpenItems />
    <App />
  </>,
);
