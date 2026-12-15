---
layout: post
permalink: /notes/
title: Notes de Max
---

{%- comment -%} "valeur du front matter (topic):libellé affiché". Les notes "Travel" sont sur /voyages/. {%- endcomment -%}
{%- assign topics = "Career & Work:Carrière & Travail|Money & Finance:Argent & Finance|Tech & Dev:Tech & Dev|Health & Sports:Santé & Sport|Life & Personal:Vie & Perso" | split: "|" -%}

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
  {% if topic_posts.size > 0 %}
  <ul class="post-list">
    {% for post in topic_posts %}
    <li class="post-item">
      <a class="post-item-link" href="{{ post.url }}">{% if post.emoji %}<span class="post-item-emoji" aria-hidden="true">{{ post.emoji }}</span>{% endif %}{{ post.title }}</a>
      <span class="post-item-meta">
        <time datetime="{{ post.date | date_to_xmlschema }}">{% include date-fr.html date=post.date month=true %}</time>
        · {{ post.read_minutes }} min{% if post.language == "en" %} · <span title="En anglais">🇬🇧</span>{% endif %}
      </span>
    </li>
    {% endfor %}
  </ul>
  {% endif %}
</section>
  {% endif %}
{% endfor %}
