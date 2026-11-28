{
  "lenses": {
    "0": {
      "order": 0,
      "parts": {
        "0": {
          "position": { "x": 0, "y": 0, "colSpan": 6, "rowSpan": 2 },
          "metadata": {
            "type": "Extension/HubsExtension/PartType/MarkdownPart",
            "inputs": [],
            "settings": {
              "content": {
                "settings": {
                  "content": "## Cap90 - Supervision\nDisponibilité, requêtes en échec, latence. Alertes : e-mail via l'Action Group.",
                  "title": "",
                  "subtitle": ""
                }
              }
            }
          }
        },
        "1": {
          "position": { "x": 0, "y": 2, "colSpan": 6, "rowSpan": 4 },
          "metadata": {
            "type": "Extension/HubsExtension/PartType/MonitorChartPart",
            "inputs": [
              {
                "name": "options",
                "value": {
                  "chart": {
                    "title": "Requêtes",
                    "metrics": [
                      {
                        "resourceMetadata": { "id": "${appinsights_id}" },
                        "name": "requests/count",
                        "namespace": "microsoft.insights/components",
                        "aggregationType": 7,
                        "metricVisualization": { "displayName": "Requêtes" }
                      }
                    ]
                  }
                }
              }
            ]
          }
        },
        "2": {
          "position": { "x": 6, "y": 2, "colSpan": 6, "rowSpan": 4 },
          "metadata": {
            "type": "Extension/HubsExtension/PartType/MonitorChartPart",
            "inputs": [
              {
                "name": "options",
                "value": {
                  "chart": {
                    "title": "Requêtes en échec",
                    "metrics": [
                      {
                        "resourceMetadata": { "id": "${appinsights_id}" },
                        "name": "requests/failed",
                        "namespace": "microsoft.insights/components",
                        "aggregationType": 7,
                        "metricVisualization": { "displayName": "Échecs" }
                      }
                    ]
                  }
                }
              }
            ]
          }
        }
      }
    }
  },
  "metadata": {
    "model": {}
  }
}
