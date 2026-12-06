import { Component, type ErrorInfo, type ReactNode } from "react";

interface State { message: string | null }

/** Évite la page blanche : toute erreur d'affichage est montrée à l'utilisateur. */
export class ErrorBoundary extends Component<{ children: ReactNode }, State> {
  state: State = { message: null };

  static getDerivedStateFromError(error: unknown): State {
    return { message: error instanceof Error ? error.message : String(error) };
  }

  componentDidCatch(error: Error, info: ErrorInfo) {
    console.error("Erreur d'affichage", error, info.componentStack);
  }

  render() {
    if (this.state.message === null) return this.props.children;
    return (
      <main className="card narrow">
        <h1>Une erreur est survenue</h1>
        <p role="alert" className="alert error">{this.state.message}</p>
        <button onClick={() => window.location.reload()}>Recharger</button>
      </main>
    );
  }
}
