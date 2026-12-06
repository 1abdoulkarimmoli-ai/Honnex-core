import { Component, StrictMode, type ErrorInfo, type ReactNode } from "react";
import { createRoot } from "react-dom/client";
import { App } from "./App";
import { configError } from "./lib/supabase";
import "./styles.css";

class ErrorBoundary extends Component<{ children: ReactNode }, { error: Error | null }> {
  state = { error: null as Error | null };
  static getDerivedStateFromError(error: Error) {
    return { error };
  }
  componentDidCatch(error: Error, info: ErrorInfo) {
    console.error(error, info.componentStack);
  }
  render() {
    if (this.state.error) {
      return (
        <main className="card narrow">
          <h1>Erreur d'affichage</h1>
          <p role="alert" className="alert error">{this.state.error.message}</p>
        </main>
      );
    }
    return this.props.children;
  }
}

function Root() {
  if (configError) {
    return (
      <main className="card narrow">
        <h1>Configuration</h1>
        <p role="alert" className="alert error">{configError}</p>
      </main>
    );
  }
  return <App />;
}

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <ErrorBoundary>
      <Root />
    </ErrorBoundary>
  </StrictMode>,
);
