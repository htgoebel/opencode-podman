"""Minimale Mistral Chat Completion mit dem offiziellen Python SDK.

Installation:
    pip install mistralai

API-Schlüssel in Mistral Studio generieren:
    1. Gehe zu https://console.mistral.ai/
    2. Melde dich an und wechsle zu "API Keys"
    3. Klicke "Create new key" und kopiere den Schlüssel

API-Schlüssel als Umgebungsvariable setzen:
    export MISTRAL_API_KEY="dein_api_schluessel_hier"

Ausführen:
    python main.py
"""

import os

from mistralai import Mistral


def main() -> None:
    api_key = os.environ.get("MISTRAL_API_KEY")
    if not api_key:
        raise EnvironmentError(
            "MISTRAL_API_KEY ist nicht gesetzt. "
            "Setze sie mit: export MISTRAL_API_KEY=\"dein_schluessel\""
        )

    client = Mistral(api_key=api_key)

    response = client.chat.complete(
        model="mistral-small-latest",
        messages=[
            {
                "role": "user",
                "content": "Erkläre in einem Satz, was Mistral AI macht.",
            }
        ],
    )

    print(response.choices[0].message.content)


if __name__ == "__main__":
    main()
