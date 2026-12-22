"""Small deterministic lifecycle model; only trusted local Apollo hooks can change it."""
from dataclasses import dataclass, field

@dataclass
class SessionState:
    grace: float = 300
    active: set[str] = field(default_factory=set)
    deadline: float | None = None
    mode: str = "local"
    input_marker: int | None = None

    def event(self, event: str, client: str, now: float, input_marker: int | None):
        if event == "connect":
            self.active.add(client)
            self.mode = "remote"
            self.deadline = None
        elif event == "disconnect":
            if client not in self.active:
                return
            self.active.remove(client)
            if not self.active and self.mode == "remote":
                self.deadline = now + self.grace
                self.input_marker = input_marker
        elif event == "local":
            self.mode = "local"
            self.deadline = None
        else:
            raise ValueError("Unknown event")

    def tick(self, now: float, input_marker: int | None) -> str | None:
        if self.deadline is None or self.active or self.mode != "remote":
            return None
        # Treat every input event as local in the grace period. False cancellations
        # are preferable to sleeping a PC someone is using.
        if input_marker is None or self.input_marker is None or input_marker != self.input_marker:
            self.mode = "local"
            self.deadline = None
            return "local"
        if now >= self.deadline:
            self.deadline = None
            return "sleep"
        return None
