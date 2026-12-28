# Future AI and MCP Extension

## Apple Foundation Models
Use only as an intent and explanation layer. Define typed tools such as searchDestination, setCountryProviderPolicy, applyTariff, addAmenityStop, comparePlans and requestReplan. Domain services remain authoritative.

Requirements:
- structured generated output
- explicit user confirmation for material trip changes while navigating
- no invented prices, stations, availability or SoC
- graceful fallback when the model is unavailable or unsupported
- privacy review before sending any data beyond on-device processing

## MCP
Do not add MCP to the initial client architecture. Preserve clean application APIs so a future server can expose controlled tools for route libraries, fleet integrations or external assistants. Authentication, authorization, rate limiting and location-data minimization are mandatory before exposure.
