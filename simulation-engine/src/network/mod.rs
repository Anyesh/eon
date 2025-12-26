use crate::simulation::{SimulationControl, SimulationState};
use futures_util::{SinkExt, StreamExt};
use serde::{Deserialize, Serialize};
use std::sync::Arc;
use tokio::sync::{broadcast, RwLock};
use tokio_tungstenite::tungstenite::Message;

pub type StateUpdate = String; // JSON string of world snapshot

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "type")]
pub enum ClientMessage {
    #[serde(rename = "select_agent")]
    SelectAgent { agent_id: String },
    #[serde(rename = "control")]
    Control { action: ControlAction },
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ControlAction {
    Pause,
    Resume,
    TogglePause,
    Reset,
    SpeedUp,
    SlowDown,
    #[serde(rename = "set_speed")]
    SetSpeed { speed: f32 },
    Save,
    #[serde(rename = "load")]
    Load { filename: String },
    ListSaves,
}

/// WebSocket server that broadcasts simulation state to connected clients
pub async fn start_server(
    simulation: Arc<RwLock<SimulationState>>,
    control: SimulationControl,
    port: u16,
) -> Result<(), Box<dyn std::error::Error>> {
    let addr = format!("127.0.0.1:{}", port);
    let listener = tokio::net::TcpListener::bind(&addr).await?;

    println!("WebSocket server listening on: ws://{}", addr);

    // Create broadcast channel for state updates
    let (tx, _rx) = broadcast::channel::<StateUpdate>(100);
    let tx = Arc::new(tx);

    // Spawn task to periodically broadcast simulation state
    let broadcast_simulation = simulation.clone();
    let broadcast_tx = tx.clone();
    tokio::spawn(async move {
        loop {
            tokio::time::sleep(tokio::time::Duration::from_millis(33)).await; // ~30 FPS

            let state = broadcast_simulation.read().await;
            let snapshot = state.snapshot();

            if let Ok(json) = serde_json::to_string(&snapshot) {
                let _ = broadcast_tx.send(json);
            }
        }
    });

    // Accept WebSocket connections
    while let Ok((stream, addr)) = listener.accept().await {
        println!("New connection from: {}", addr);

        let tx = tx.clone();
        let simulation = simulation.clone();
        let control = control.clone();

        tokio::spawn(handle_connection(stream, tx, simulation, control));
    }

    Ok(())
}

async fn handle_connection(
    stream: tokio::net::TcpStream,
    state_tx: Arc<broadcast::Sender<StateUpdate>>,
    simulation: Arc<RwLock<SimulationState>>,
    control: SimulationControl,
) {
    let ws_stream = match tokio_tungstenite::accept_async(stream).await {
        Ok(ws) => ws,
        Err(e) => {
            eprintln!("WebSocket handshake error: {}", e);
            return;
        }
    };

    println!("WebSocket connection established");

    let (mut ws_sender, mut ws_receiver) = ws_stream.split();

    // Subscribe to state updates
    let mut state_rx = state_tx.subscribe();

    // Send initial full state
    {
        let state = simulation.read().await;
        let snapshot = state.snapshot();
        println!("Sending snapshot with {} agents, {} food", snapshot.agents.len(), snapshot.food.len());
        if let Ok(json) = serde_json::to_string(&snapshot) {
            if let Err(e) = ws_sender.send(Message::Text(json)).await {
                eprintln!("Error sending initial state: {}", e);
                return;
            }
        }
    }

    loop {
        tokio::select! {
            // Receive state updates and forward to client
            Ok(state_json) = state_rx.recv() => {
                if let Err(e) = ws_sender.send(Message::Text(state_json)).await {
                    eprintln!("Error sending state update: {}", e);
                    break;
                }
            }

            // Receive messages from client
            Some(msg) = ws_receiver.next() => {
                match msg {
                    Ok(Message::Text(text)) => {
                        handle_client_message(&text, &simulation, &control).await;
                    }
                    Ok(Message::Close(_)) => {
                        println!("Client disconnected");
                        break;
                    }
                    Err(e) => {
                        eprintln!("WebSocket error: {}", e);
                        break;
                    }
                    _ => {}
                }
            }
        }
    }

    println!("Connection closed");
}

async fn handle_client_message(
    text: &str,
    simulation: &Arc<RwLock<SimulationState>>,
    control: &SimulationControl,
) {
    match serde_json::from_str::<ClientMessage>(text) {
        Ok(ClientMessage::SelectAgent { agent_id }) => {
            println!("Client selected agent: {}", agent_id);
            // TODO: Send detailed agent info
        }
        Ok(ClientMessage::Control { action }) => {
            match action {
                ControlAction::Pause => {
                    control.set_paused(true);
                    println!("Simulation PAUSED");
                }
                ControlAction::Resume => {
                    control.set_paused(false);
                    println!("Simulation RESUMED");
                }
                ControlAction::TogglePause => {
                    let now_paused = control.toggle_pause();
                    println!("Simulation {}", if now_paused { "PAUSED" } else { "RESUMED" });
                }
                ControlAction::SpeedUp => {
                    control.speed_up();
                    println!("Speed: {:.2}x", control.get_speed());
                }
                ControlAction::SlowDown => {
                    control.slow_down();
                    println!("Speed: {:.2}x", control.get_speed());
                }
                ControlAction::SetSpeed { speed } => {
                    control.set_speed(speed);
                    println!("Speed set to: {:.2}x", control.get_speed());
                }
                ControlAction::Reset => {
                    println!("Reset not implemented yet");
                }
                ControlAction::Save => {
                    let state = simulation.read().await;
                    match state.save_state() {
                        Ok(filename) => println!("=== SAVED to {} ===", filename),
                        Err(e) => eprintln!("Save failed: {}", e),
                    }
                }
                ControlAction::Load { filename } => {
                    let mut state = simulation.write().await;
                    match state.load_state(&filename) {
                        Ok(()) => println!("=== LOADED from {} ===", filename),
                        Err(e) => eprintln!("Load failed: {}", e),
                    }
                }
                ControlAction::ListSaves => {
                    use crate::ai::python_bridge::with_brain_manager;
                    match with_brain_manager(|manager| manager.list_saves()) {
                        Ok(files) => {
                            println!("=== Available saves ===");
                            for f in files {
                                println!("  {}", f);
                            }
                        }
                        Err(e) => eprintln!("Failed to list saves: {}", e),
                    }
                }
            }
        }
        Err(e) => {
            eprintln!("Failed to parse client message: {} - {}", text, e);
        }
    }
}
