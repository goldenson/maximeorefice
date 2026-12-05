---
layout: post
permalink: /notes/
title: Notes de Max
---

{%- assign date_format = site.minima.date_format | default: "%Y-%m-%d" -%}
{%- comment -%} "valeur du front matter (topic):libellé affiché" {%- endcomment -%}
{%- assign topics = "Travel:Voyages|Career & Work:Carrière & Travail|Money & Finance:Argent & Finance|Tech & Dev:Tech & Dev|Health & Sports:Santé & Sport|Life & Personal:Vie & Perso" | split: "|" -%}

<nav class="notes-toc" aria-label="Catégories">
  {% for entry in topics %}
    {%- assign topic = entry | split: ":" | first -%}
    {%- assign label = entry | split: ":" | last -%}
    {%- assign topic_posts = site.posts | where: "topic", topic -%}
    {% if topic_posts.size > 0 %}
  <a href="#{{ label | slugify }}">{{ label }} <span class="notes-toc-count">{{ topic_posts.size }}</span></a>
    {% endif %}
  {% endfor %}
</nav>

{% for entry in topics %}
  {%- assign topic = entry | split: ":" | first -%}
  {%- assign label = entry | split: ":" | last -%}
  {%- assign topic_posts = site.posts | where: "topic", topic -%}
  {% if topic_posts.size > 0 %}
<section class="notes-group">
  <h2 id="{{ label | slugify }}">{{ label }}</h2>
  {%- if topic == "Travel" -%}
  <p class="notes-map-link"><a href="/2020/03/07/voyages/">🌍 Voir la carte de mes voyages →</a></p>
    {%- assign travel_cards = topic_posts | where_exp: "post", "post.image" -%}
    {%- assign topic_posts = topic_posts | where_exp: "post", "post.image == nil" -%}
  <ul class="travel-grid">
    {% for post in travel_cards %}
    <li>
      <a class="travel-card" href="{{ post.url }}">
        <img src="{{ post.image | relative_url }}" alt="" loading="lazy" decoding="async">
        <span class="travel-card-text">
          <span class="travel-card-title">{{ post.title }}</span>
          <span class="travel-card-year">{{ post.date | date: "%Y" }}</span>
        </span>
      </a>
    </li>
    {% endfor %}
  </ul>
  {%- endif -%}
  {% if topic_posts.size > 0 %}
  <ul class="post-list">
    {% for post in topic_posts %}
      {%- assign read_time = post.content | number_of_words | divided_by: 200 | plus: 1 -%}
    <li class="post-item">
      <a class="post-item-link" href="{{ post.url }}">{{ post.title }}</a>
      <span class="post-item-meta">
        <time datetime="{{ post.date | date_to_xmlschema }}">{{ post.date | date: date_format }}</time>
        · {{ read_time }} min{% if post.language == "en" %} · <span title="En anglais">🇬🇧</span>{% endif %}
      </span>
    </li>
    {% endfor %}
  </ul>
  {% endif %}
</section>
  {% endif %}
{% endfor %}
