# Impressum

## Angaben gemäß § 5 DDG

{{ operator.name }}  
{% for line in operator.address %}
{{ line }}  
{% endfor %}

## Kontakt

E-Mail: [{{ operator.email }}](mailto:{{ operator.email }})  
{% if operator.phone %}
Telefon: {{ operator.phone }}  
{% endif %}
{% if operator.contact_form %}
Kontaktformular: [{{ operator.contact_form }}]({{ operator.contact_form }})
{% endif %}
