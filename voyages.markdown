---
layout: post
title: Voyages
permalink: /voyages/
description: "Pays et villes visités, et les prochaines destinations."
---

Pays, villes visités et futures destinations.

{% include travel-map.html %}

## Carnets 📸

{% include travel-grid.html %}

{% if site.data.travels.booked and site.data.travels.booked.size > 0 %}
## Réservé 🧿

{% include travel-list.html list="booked" %}
{% endif %}

## À faire ✈️

{% include travel-list.html list="wishlist" %}
